import Foundation
import SwiftUI
import NetworkExtension
import UniformTypeIdentifiers
import UIKit
import CoreLocation

enum CaptureMode: String, CaseIterable, Identifiable {
    case manual = "Manuálny"
    case combined = "Kombinovaný"
    case camera = "Wi-Fi kamera"
    var id: String { rawValue }
}

@MainActor
final class AppSettings: ObservableObject {
    @AppStorage("setupComplete") var setupComplete = false
    @AppStorage("captureMode") var captureMode = CaptureMode.combined.rawValue
    @AppStorage("cameraBrand") var cameraBrand = "Iná"
    @AppStorage("cameraModel") var cameraModel = ""
    @AppStorage("cameraSSID") var cameraSSID = ""
    @AppStorage("cameraManifestURL") var cameraManifestURL = ""
    @AppStorage("retentionDays") var retentionDays = 30
    @AppStorage("secondsBefore") var secondsBefore = 20
    @AppStorage("secondsAfter") var secondsAfter = 20
    @AppStorage("allowCellularTransfer") var allowCellularTransfer = false
    @AppStorage("redactBeforeSharing") var redactBeforeSharing = true
    @Published var cameraProfiles = CameraProfiles.load(.standard)

    func selectCamera(_ id: UUID) {
        cameraProfiles.select(id, defaults: .standard)
        resetConnectionState()
    }

    func addCamera(_ name: String) {
        cameraProfiles.add(name, defaults: .standard)
        resetConnectionState()
    }

    private func resetConnectionState() {
        connectionMessage = "Pripojenie neoverené"
        currentWiFiMessage = ""
        wifiVerificationMessage = "Wi-Fi kamery neoverená"
        showManualWiFiHelp = false
        wifiInstructionsVisible = false
    }

    @Published var connectionMessage = "Pripojenie neoverené"
    @Published var showManualWiFiHelp = false
    @Published var currentWiFiMessage = ""
    @Published var wifiInstructionsVisible = false
    @Published var wifiVerificationMessage = "Wi-Fi kamery neoverená"

    func useCurrentWiFi() {
        let profileID = cameraProfiles.activeID
        NEHotspotNetwork.fetchCurrent { [weak self] network in
            Task { @MainActor in
                guard let self, self.cameraProfiles.activeID == profileID else { return }
                if let ssid = network?.ssid, !ssid.isEmpty {
                    self.cameraSSID = ssid
                    self.currentWiFiMessage = "Načítaná aktuálna sieť: " + ssid
                } else {
                    self.currentWiFiMessage = "Názov siete nie je dostupný. iOS ho môže sprístupniť až po povolení polohy a pripojení k Wi-Fi. Pri inštalácii cez Sideloadly môžu chýbať potrebné oprávnenia."
                }
            }
        }
    }

    func verifyCurrentCameraWiFi() {
        let profileID = cameraProfiles.activeID
        let expected = cameraSSID.trimmingCharacters(in: .whitespacesAndNewlines)
        NEHotspotNetwork.fetchCurrent { [weak self] network in
            Task { @MainActor in
                guard let self, self.cameraProfiles.activeID == profileID else { return }
                guard let actual = network?.ssid, !actual.isEmpty else {
                    self.wifiVerificationMessage = "iOS neposkytol názov aktuálnej Wi-Fi. Pri Sideloadly môže chýbať oprávnenie Access WiFi Information. Skontroluj pripojenie ručne v Nastavenia → Wi-Fi."
                    return
                }
                self.currentWiFiMessage = "iPhone je pripojený k: " + actual
                if expected.isEmpty {
                    self.cameraSSID = actual
                    self.wifiVerificationMessage = "Aktuálna Wi-Fi načítaná. Over, či patrí kamere."
                } else if actual == expected {
                    self.wifiVerificationMessage = "SSID sa zhoduje s kamerou. Prístup k videu zatiaľ nie je overený."
                } else {
                    self.wifiVerificationMessage = "Pripojená sieť " + actual + " sa nezhoduje s vybranou kamerou " + expected + "."
                }
            }
        }
    }

    func joinCameraWiFi(password: String) {
        let profileID = cameraProfiles.activeID
        let ssid = cameraSSID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !ssid.isEmpty else {
            connectionMessage = "Zadaj názov Wi-Fi siete kamery (SSID)."
            return
        }
        let configuration: NEHotspotConfiguration
        if password.isEmpty {
            configuration = NEHotspotConfiguration(ssid: ssid)
        } else {
            guard password.utf8.count >= 8 else {
                connectionMessage = "Heslo WPA/WPA2 musí mať aspoň 8 znakov."
                return
            }
            configuration = NEHotspotConfiguration(ssid: ssid, passphrase: password, isWEP: false)
        }
        configuration.joinOnce = false
        connectionMessage = "Žiadosť o pripojenie odoslaná…"
        NEHotspotConfigurationManager.shared.apply(configuration) { [weak self] error in
            Task { @MainActor in
                guard self?.cameraProfiles.activeID == profileID else { return }
                if let error {
                    let nsError = error as NSError
                    self?.connectionMessage = "Wi-Fi chyba (kód " + String(nsError.code) + "): " + error.localizedDescription
                    self?.showManualWiFiHelp = true
                    self?.wifiInstructionsVisible = true
                    if nsError.domain == "NEHotspotConfigurationErrorDomain" && nsError.code == 8 {
                        self?.connectionMessage += " iOS odmietol automatické pripojenie. Ak je Wi-Fi už pripojená, použi Overiť kameru na aktuálnej Wi-Fi."
                    }
                } else {
                    self?.connectionMessage = "iOS prijal žiadosť o Wi-Fi. Komunikácia s kamerou zatiaľ NIE JE overená."
                }
            }
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @State private var newCameraName = ""
    @State private var addingCamera = false
    @State private var wifiPassword = ""
    @State private var revealWiFiPassword = false
    @EnvironmentObject private var store: IncidentStore
    @State private var selectingBackupFolder = false
    @State private var backupMessage: String?
    @State private var cameraRecordings: [CameraRecording] = []
    @State private var cameraBusy = false
    @AppStorage("cameraBLEIdentifier") private var savedBluetoothID = ""
    @StateObject private var bluetooth = BluetoothCameraDiscovery()
    @StateObject private var buildChecker = GitHubBuildChecker()
    @StateObject private var wifiMonitor = WiFiConnectivityMonitor()
    @StateObject private var protocolDiagnostics = CameraProtocolDiagnostics()
    @StateObject private var serviceDiscovery = CameraServiceDiscovery()
    @AppStorage("cameraLocalIP") private var cameraLocalIP = ""

    var body: some View {
        Form {
            Section("Pripojenie kamery") {
                Text("1. V Nastaveniach iPhonu sa pripoj k Wi-Fi kamery a vráť sa sem.")
                Text("2. Povoľ RoadProofly prístup k lokálnej sieti, ak sa iPhone opýta.")
                Button(cameraBusy ? "Hľadám zariadenie…" : "Vyhľadať zariadenie na aktuálnej Wi-Fi") {
                    findCameraAddress()
                }
                .disabled(cameraBusy)
                Text(settings.connectionMessage)
                if !cameraLocalIP.isEmpty {
                    LabeledContent("Nájdená alebo zadaná IP", value: cameraLocalIP)
                    Text("Odpovedajúca IP sama nepotvrdzuje, že ide o podporovanú kameru.")
                }
                NavigationLink("3. Otvoriť párovanie a album 70mai") { MaiAlbumView() }
                Text("Album a prenos závisia od konkrétneho modelu a firmvéru. Otváraj ich so zaparkovaným autom.")
            }
            Section("Prvé nastavenie") {
                Picker("Režim", selection: $settings.captureMode) {
                    ForEach(CaptureMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode.rawValue)
                    }
                }
                Toggle("Úvodné nastavenie dokončené", isOn: $settings.setupComplete)
            }
            Section("Moje kamery") {
                Picker("Aktívna kamera", selection: Binding(get: { settings.cameraProfiles.activeID }, set: settings.selectCamera)) {
                    ForEach(settings.cameraProfiles.profiles) { profile in Text(profile.name).tag(profile.id) }
                }
                Button("Pridať ďalšiu kameru") { newCameraName = ""; addingCamera = true }
            }.disabled(cameraBusy || store.activeJourneyID != nil)
            .alert("Nová kamera", isPresented: $addingCamera) {
                TextField("Názov kamery alebo vozidla", text: $newCameraName)
                Button("Pridať") { settings.addCamera(newCameraName.trimmingCharacters(in: .whitespacesAndNewlines)) }
                    .disabled(newCameraName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("Zrušiť", role: .cancel) {}
            }
            Section("Palubná kamera") {
                Picker("Značka", selection: $settings.cameraBrand) {
                    ForEach(CameraCatalog.brands) { brand in
                        Text(brand.displayName).tag(brand.id)
                    }
                }
                TextField("Model kamery (voliteľné)", text: $settings.cameraModel)
                Text("Podpora videa sa overuje samostatne pre každý model. Dostupnosť značky v zozname neznamená funkčnú integráciu.")
                    .font(.footnote).foregroundStyle(.secondary)
                TextField("Wi-Fi názov siete (SSID)", text: $settings.cameraSSID)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Label(wifiMonitor.status, systemImage: wifiMonitor.wifiAvailable ? "wifi" : "wifi.slash")
                    .font(.footnote)
                    .foregroundStyle(wifiMonitor.wifiAvailable ? .green : .secondary)
                Button("Použiť aktuálne pripojenú Wi-Fi (ak iOS povolí)") {
                    settings.useCurrentWiFi()
                }
                Button("Vložiť názov Wi-Fi zo schránky") {
                    if let pasted = UIPasteboard.general.string, !pasted.isEmpty {
                        settings.cameraSSID = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                }
                if !settings.currentWiFiMessage.isEmpty {
                    Text(settings.currentWiFiMessage)
                        .font(.footnote).foregroundStyle(.secondary)
                }
                HStack {
                    Group {
                        if revealWiFiPassword {
                            TextField("Heslo Wi-Fi kamery", text: $wifiPassword)
                        } else {
                            SecureField("Heslo Wi-Fi kamery", text: $wifiPassword)
                        }
                    }
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    Button(revealWiFiPassword ? "Skryť" : "Zobraziť") {
                        revealWiFiPassword.toggle()
                    }
                }
                Text("iOS nepovoľuje aplikáciám vypísať okolité Wi-Fi siete. Pripojenie cez systémové nastavenia funguje aj bez špeciálnych oprávnení aplikácie.")
                    .font(.footnote).foregroundStyle(.secondary)
                DisclosureGroup("Pripojenie k zadanej Wi-Fi (vyžaduje oprávnenie iOS)") {
                    Button("Požiadať iOS o pripojenie") {
                        settings.joinCameraWiFi(password: wifiPassword)
                    }
                }
                Button("Overiť kameru na aktuálnej Wi-Fi (bez opätovného pripájania)") {
                    wifiMonitor.stop()
                    wifiMonitor.start()
                    let host = cameraLocalIP.trimmingCharacters(in: .whitespacesAndNewlines)
                    if host.isEmpty {
                        settings.connectionMessage = "Najprv zadaj lokálnu IP adresu kamery v sekcii Diagnostika protokolu kamery."
                    } else {
                        settings.connectionMessage = "Overujem komunikáciu na aktuálnej Wi-Fi bez zmeny pripojenia…"
                        Task {
                            await protocolDiagnostics.diagnose(host: host)
                            settings.connectionMessage = protocolDiagnostics.summary
                        }
                    }
                }
                Button("Skontrolovať dostupnosť Wi-Fi") {
                    wifiMonitor.stop()
                    wifiMonitor.start()
                    settings.verifyCurrentCameraWiFi()
                }
                Text(settings.wifiVerificationMessage)
                    .font(.footnote).foregroundStyle(.secondary)
                Text("Názov siete môže zostať skrytý. Komunikáciu s kamerou overuj samostatne cez lokálnu IP adresu.")
                    .font(.footnote).foregroundStyle(.secondary)
                DisclosureGroup("Postup pripojenia cez systémové Wi-Fi") {
                    Text("1. Zapni Wi-Fi hotspot na autokamere.")
                    Text("2. Otvor na iPhone Nastavenia → Wi-Fi.")
                    Text("3. Ťukni na sieť kamery v zozname. Ak si sa už pripájal a iPhone si heslo pamätá, nemusíš ho zadávať znova.")
                    Text("4. Vráť sa do RoadProofly a stlač Overiť aktuálne pripojenie.")
                    Text("Upozornenie Bez internetu pri Wi-Fi kamery je normálne.")
                    Button("Otvoriť nastavenia RoadProofly") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                    Text("iOS neponúka verejné API na otvorenie zoznamu Wi-Fi sietí priamo v cudzej aplikácii. Tlačidlo vyššie otvorí nastavenia aplikácie, nie zoznam Wi-Fi.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Text(settings.connectionMessage)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Text("Pripojenie k Wi-Fi neznamená prístup k videám. Protokol sa overuje podľa konkrétneho modelu.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Zariadenia na lokálnej sieti") {
                Button(serviceDiscovery.scanning ? "Zastaviť hľadanie služieb" : "Vyhľadať dostupné sieťové služby") {
                    if serviceDiscovery.scanning { serviceDiscovery.stop() }
                    else { serviceDiscovery.start() }
                }
                Text(serviceDiscovery.status).font(.footnote).foregroundStyle(.secondary)
                ForEach(serviceDiscovery.services.filter {
                    $0.type == "_rtsp._tcp" || $0.type == "_onvif._tcp" ||
                    $0.name.localizedCaseInsensitiveContains("camera") ||
                    $0.name.localizedCaseInsensitiveContains("dashcam")
                }) { service in
                    VStack(alignment: .leading) {
                        Text(service.name)
                        Text(service.type + " · " + service.domain)
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                if serviceDiscovery.scanning && serviceDiscovery.services.allSatisfy({
                    $0.type != "_rtsp._tcp" && $0.type != "_onvif._tcp" &&
                    !$0.name.localizedCaseInsensitiveContains("camera") &&
                    !$0.name.localizedCaseInsensitiveContains("dashcam")
                }) {
                    Text("Zatiaľ sa nenašla služba pripomínajúca kameru. Bežné tlačiarne a webové služby sú skryté; niektoré kamery sa cez Bonjour vôbec neoznamujú.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Text("Hľadanie cez Bonjour funguje iba pre zariadenia, ktoré tieto služby oznamujú. Nejde o zoznam Wi-Fi sietí ani potvrdenie kompatibility videa.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Diagnostika protokolu kamery") {
                Button(cameraBusy ? "Hľadám lokálne zariadenie…" : "Navrhnúť IP adresu z aktuálnej Wi-Fi") {
                    findCameraAddress()
                }
                .disabled(cameraBusy)
                TextField("Lokálna IP adresa kamery", text: $cameraLocalIP)
                    .keyboardType(.numbersAndPunctuation)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button(protocolDiagnostics.busy ? "Overujem…" : "Overiť komunikáciu s kamerou") {
                    Task { await protocolDiagnostics.diagnose(host: cameraLocalIP) }
                }
                .disabled(protocolDiagnostics.busy)
                Text(protocolDiagnostics.summary)
                    .font(.footnote).foregroundStyle(.secondary)
                ForEach(protocolDiagnostics.results) { item in
                    LabeledContent(item.endpoint, value: item.result)
                        .font(.caption)
                }
                Text("Test odošle iba čítaciu HTTP HEAD požiadavku na zadanú lokálnu IP adresu. Nemení nastavenia kamery. Výsledok nie je dôkaz podpory sťahovania videí.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Bluetooth zariadenia") {
                Button(bluetooth.scanning ? "Zastaviť hľadanie" : "Vyhľadať Bluetooth LE zariadenia") {
                    if bluetooth.scanning { bluetooth.stop() } else { bluetooth.begin() }
                }
                if let id = UUID(uuidString: savedBluetoothID), bluetooth.selected == nil {
                    Button("Pripojiť uložené Bluetooth zariadenie") {
                        bluetooth.connect(id)
                    }
                }
                if bluetooth.selected != nil {
                    Button("Odpojiť Bluetooth zariadenie") { bluetooth.disconnect() }
                }
                Text(bluetooth.status).font(.footnote).foregroundStyle(.secondary)
                ForEach(bluetooth.devices) { device in
                    VStack(alignment: .leading) {
                        Button(device.name) { bluetooth.connect(device.id) }
                            .disabled(bluetooth.selected != nil)
                        Text("Signál: " + String(device.rssi) + " dBm")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Text("iOS nedovoľuje vypísať všetky systémovo spárované zariadenia. Zobrazené sú dostupné Bluetooth LE zariadenia. Ich nájdenie ešte neznamená kompatibilitu ani prístup k videu.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Album kamery") {
                NavigationLink("Spárovať a otvoriť album 70mai") { MaiAlbumView() }
                Text("Pre modely s lokálnym CGI rozhraním a potvrdením na kamere.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Album BlackVue alebo HTTP zoznam") {
                Button("Použiť adresu albumu BlackVue") {
                    let host = cameraLocalIP.isEmpty ? "192.168.8.1" : cameraLocalIP
                    settings.cameraManifestURL = "http://" + host + "/blackvue_vod.cgi"
                }.disabled(cameraBusy)
                TextField("URL zoznamu nahrávok", text: $settings.cameraManifestURL)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .keyboardType(.URL)
                Button(cameraBusy ? "Načítavam…" : "Overiť a načítať nahrávky") {
                    cameraBusy = true
                    cameraRecordings = []
                    Task {
                        defer { cameraBusy = false }
                        do {
                            guard let url = URL(string: settings.cameraManifestURL) else {
                                throw CameraHTTPError.invalidEndpoint
                            }
                            cameraRecordings = try await CameraHTTPService.list(manifestURL: url)
                            settings.connectionMessage = "HTTP odpoveď overená: " + String(cameraRecordings.count) + " nahrávok"
                        } catch {
                            settings.connectionMessage = "HTTP rozhranie: " + error.localizedDescription
                        }
                    }
                }
                .disabled(cameraBusy)
                Text(settings.connectionMessage).font(.footnote)
                ForEach(cameraRecordings) { recording in
                    VStack(alignment: .leading) {
                        Text(recording.name ?? recording.id)
                        Menu("Priradiť video k incidentu") {
                            ForEach(store.incidents) { incident in
                                Button(incident.occurredAt.formatted(date: .abbreviated, time: .standard)) {
                                    cameraBusy = true
                                    Task {
                                        defer { cameraBusy = false }
                                        do {
                                            let file = try await CameraHTTPService.download(recording)
                                            defer { try? FileManager.default.removeItem(at: file) }
                                            try await store.attachVideo(from: file, to: incident.id, recordingStart: recording.startedAt)
                                            settings.connectionMessage = "Video uložené k incidentu " + incident.id.uuidString
                                        } catch {
                                            settings.connectionMessage = "Prenos zlyhal: " + error.localizedDescription
                                        }
                                    }
                                }
                            }
                        }
                        .disabled(cameraBusy || store.incidents.isEmpty)
                    }
                }
                Text("BlackVue používa lokálny index blackvue_vod.cgi. Pre ostatné adaptéry zadaj adresu kompatibilného JSON zoznamu.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Incidentné klipy") {
                Stepper("Pred udalosťou: \(settings.secondsBefore) s", value: $settings.secondsBefore, in: 5...120, step: 5)
                Stepper("Po udalosti: \(settings.secondsAfter) s", value: $settings.secondsAfter, in: 5...120, step: 5)
                Text("Interval sa eviduje. Automatické získanie a strih videa ešte nie sú dostupné.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Úložisko a súkromie") {
                Stepper("Uchovávanie: \(settings.retentionDays) dní", value: $settings.retentionDays, in: 1...365)
                Toggle("Vyžadovať anonymizáciu pred zdieľaním", isOn: $settings.redactBeforeSharing)
                Text("Anonymizácia videa zatiaľ nie je dostupná. Ak je prepínač zapnutý, zdieľanie videa je zablokované.")
                    .font(.footnote).foregroundStyle(.secondary)
                Toggle("Povoliť mobilné dáta na prenos", isOn: $settings.allowCellularTransfer)
                Text("Retencia a prenosové pravidlá sú zatiaľ uložené nastavenia; automatické mazanie ani prenos nie sú aktívne.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Zálohovanie a retencia") {
                Button("Zálohovať databázu a originály") { selectingBackupFolder = true }
                let candidates = EvidenceMaintenance.retentionCandidates(
                    incidents: store.incidents, olderThan: settings.retentionDays)
                LabeledContent("Staršie nechránené incidenty", value: String(candidates.count))
                Text("Originály sa automaticky nemažú. Záloha vytvorí kópie v zvolenom priečinku.")
                    .font(.footnote).foregroundStyle(.secondary)
                if let backupMessage { Text(backupMessage).font(.footnote) }
            }
            Section("Verzia") {
                LabeledContent("Aplikácia", value: "RoadProofly DEV")
                Button(buildChecker.checking ? "Kontrolujem GitHub…" : "Skontrolovať nový build") {
                    Task { await buildChecker.check() }
                }
                .disabled(buildChecker.checking)
                Text(buildChecker.status)
                    .font(.footnote).foregroundStyle(.secondary)
                if let url = buildChecker.latestRunURL {
                    Link("Otvoriť build a stiahnuť IPA", destination: url)
                }
                Text("iOS nedovoľuje automaticky nainštalovať nepodpísanú IPA. Po stiahnutí je potrebné znovu použiť Sideloadly.")
                    .font(.footnote).foregroundStyle(.secondary)
                Text("Funkcie vyžadujúce komunikáciu s kamerou alebo spracovanie videa nie sú zatiaľ overené.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Nastavenia")
        .onAppear { wifiMonitor.start() }
        .onChange(of: bluetooth.connected) { _, id in
            if let id { savedBluetoothID = id.uuidString }
        }
        .onDisappear { wifiMonitor.stop(); bluetooth.stop(); bluetooth.disconnect() }
        .fileImporter(isPresented: $selectingBackupFolder, allowedContentTypes: [.folder]) { result in
            switch result {
            case .success(let folder):
                do {
                    let backup = try EvidenceMaintenance.backup(to: folder)
                    backupMessage = "Záloha vytvorená: " + String(backup.fileCount) + " súborov."
                } catch {
                    backupMessage = "Záloha zlyhala: " + error.localizedDescription
                }
            case .failure(let error):
                backupMessage = "Výber priečinka zlyhal: " + error.localizedDescription
            }
        }

    }

    private func findCameraAddress() {
        guard !cameraBusy else { return }
        cameraBusy = true
        settings.connectionMessage = "Hľadám HTTP zariadenie na aktuálnej Wi-Fi…"
        Task {
            defer { cameraBusy = false }
            let found = await CameraAddressDiscovery.findRespondingHost()
            if let found {
                cameraLocalIP = found
                settings.connectionMessage = "Na adrese " + found + " odpovedá HTTP zariadenie. Pokračuj do albumu a over párovanie."
            } else {
                settings.connectionMessage = "Zariadenie sa na bežných adresách nenašlo. Skontroluj Wi-Fi kamery a povolenie Lokálna sieť; niektoré kamery používajú iný protokol alebo adresu."
            }
        }
    }
}
