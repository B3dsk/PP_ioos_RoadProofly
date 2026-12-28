import SwiftUI
import MapKit
import AVKit

struct IncidentDetailView: View {
    @EnvironmentObject private var store: IncidentStore
    @EnvironmentObject private var settings: AppSettings
    let incidentID: UUID

    @State private var draftNotes = ""
    @State private var showVideo = false
    @State private var exportURL: URL?
    @State private var exportError: String?
    @State private var eventOffset = 20.0
    @State private var isExporting = false

    private var incident: RoadIncident? {
        store.incidents.first { $0.id == incidentID }
    }

    var body: some View {
        Form {
            if let incident {
                Section("Udalosť") {
                    LabeledContent("Dátum", value: incident.occurredAt.formatted(date: .abbreviated, time: .standard))
                    LabeledContent("Zdroj", value: incident.source)
                    LabeledContent("Video", value: incident.status.rawValue)
                    LabeledContent("Požadovaný úsek", value: "\(incident.requestedSecondsBefore ?? 20) s pred / \(incident.requestedSecondsAfter ?? 20) s po")
                    if let accuracy = incident.horizontalAccuracy {
                        LabeledContent("Presnosť GPS", value: String(format: "%.0f m", accuracy))
                    }
                }

                Section("Poloha") {
                    if let latitude = incident.latitude, let longitude = incident.longitude {
                        Map(initialPosition: .region(MKCoordinateRegion(
                            center: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
                            span: MKCoordinateSpan(latitudeDelta: 0.008, longitudeDelta: 0.008)
                        ))) {
                            Marker("Incident", coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude))
                        }
                        .frame(height: 210)
                        .accessibilityLabel("Mapa miesta incidentu")
                        Text(String(format: "%.6f, %.6f", latitude, longitude))
                            .font(.caption.monospaced())
                    } else {
                        ContentUnavailableView("Poloha nezaznamenaná", systemImage: "location.slash")
                    }
                }

                Section("Export a report") {
                    Button("Vytvoriť PDF report") {
                        do { exportURL = try IncidentExportService.makePDF(incident: incident) }
                        catch { exportError = error.localizedDescription }
                    }
                    if incident.videoFileName != nil {
                        Text("Čas udalosti v zdrojovom videu (sekundy od začiatku)")
                            .font(.footnote)
                        TextField("Sekundy", value: $eventOffset, format: .number)
                            .keyboardType(.decimalPad)
                        Button(isExporting ? "Spracúva sa…" : "Vytvoriť klip ± interval") {
                            isExporting = true
                            Task {
                                do { exportURL = try await IncidentExportService.exportClip(incident: incident, eventOffsetSeconds: eventOffset) }
                                catch { exportError = error.localizedDescription }
                                isExporting = false
                            }
                        }
                        .disabled(isExporting)
                        Text(incident.cameraEventOffset == nil ? "Zadaj čas udalosti od začiatku videa." : "Čas je predvyplnený podľa hodín kamery. Skontroluj ho podľa obrazu.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    if let exportURL {
                        ShareLink(item: exportURL) {
                            Label("Exportovať pripravený súbor", systemImage: "square.and.arrow.up")
                        }
                        .disabled(store.activeJourneyID != nil || (settings.redactBeforeSharing && exportURL.pathExtension.lowercased() != "pdf"))
                        Text(exportURL.lastPathComponent).font(.caption)
                        if store.activeJourneyID != nil {
                            Text("Zdieľanie je počas aktívnej jazdy zablokované.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        if settings.redactBeforeSharing && exportURL.pathExtension.lowercased() != "pdf" {
                            Text("Anonymizácia videa ešte nie je dostupná. Zdieľanie videa je preto zablokované; nastavenie môžeš vypnúť, iba ak chceš zdieľať video bez anonymizácie.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    if let exportError { Text(exportError).foregroundStyle(.red) }
                }

                Section("Ochrana záznamu") {
                    Toggle("Chránený incident", isOn: Binding(
                        get: { incident.isProtected ?? false },
                        set: { store.updateProtection($0, incidentID: incidentID) }
                    ))
                    Text("Ochrana sa vzťahuje na záznam v aplikácii. Nezabraňuje prepísaniu videa na SD karte kamery.")
                        .font(.footnote).foregroundStyle(.secondary)
                }

                Section("Poznámky") {
                    TextEditor(text: $draftNotes).frame(minHeight: 100)
                    Button("Uložiť poznámku") {
                        store.updateNotes(draftNotes, incidentID: incidentID)
                    }
                }

                if let name = incident.videoFileName {
                    Section("Originálny súbor") {
                        LabeledContent("Názov", value: name)
                        if let size = incident.videoByteCount {
                            LabeledContent("Veľkosť", value: ByteCountFormatter.string(fromByteCount: size, countStyle: .file))
                        }
                        if let hash = incident.videoSHA256 {
                            Text("SHA-256: " + hash)
                                .font(.caption2.monospaced())
                                .textSelection(.enabled)
                        }
                        Button("Prehrať uložený originál") { showVideo = true }
                    }
                } else {
                    Section("Video") {
                        Text("Originál ešte nie je importovaný. Požadovaný interval sa zatiaľ iba eviduje.")
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                ContentUnavailableView("Incident neexistuje", systemImage: "exclamationmark.triangle")
            }
        }
        .navigationTitle("Detail incidentu")
        .onAppear {
            draftNotes = incident?.notes ?? ""
            eventOffset = incident?.cameraEventOffset ?? 20
        }
        .sheet(isPresented: $showVideo) {
            if let incident, let name = incident.videoFileName {
                EvidencePlayerView(incidentID: incident.id, fileName: name)
            }
        }
    }
}

private struct EvidencePlayerView: View {
    let incidentID: UUID
    let fileName: String
    @Environment(\.dismiss) private var dismiss

    private var videoURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Evidence", isDirectory: true)
            .appendingPathComponent(incidentID.uuidString, isDirectory: true)
            .appendingPathComponent(fileName)
    }

    var body: some View {
        NavigationStack {
            Group {
                if FileManager.default.fileExists(atPath: videoURL.path) {
                    VideoPlayer(player: AVPlayer(url: videoURL))
                } else {
                    ContentUnavailableView("Video sa nenašlo", systemImage: "video.slash")
                }
            }
            .navigationTitle("Originál videa")
            .toolbar { ToolbarItem(placement: .confirmationAction) {
                Button("Zavrieť") { dismiss() }
            }}
        }
    }
}
