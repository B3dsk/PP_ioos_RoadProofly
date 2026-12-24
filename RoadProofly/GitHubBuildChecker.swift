import Foundation

struct GitHubWorkflowRun: Decodable {
    let id: Int
    let html_url: URL
    let head_sha: String
    let status: String
    let conclusion: String?
    let created_at: Date
}
private struct GitHubRunsResponse: Decodable {
    let workflow_runs: [GitHubWorkflowRun]
}

@MainActor
final class GitHubBuildChecker: ObservableObject {
    @Published private(set) var status = "Neskontrolované"
    @Published private(set) var latestRunURL: URL?
    @Published private(set) var latestCommit: String?
    @Published private(set) var checking = false

    func check() async {
        guard !checking else { return }
        checking = true
        defer { checking = false }
        do {
            let url = URL(string: "https://api.github.com/repos/B3dsk/PP_ioos_RoadProofly/actions/workflows/iphone-ipa.yml/runs?per_page=10")!
            var request = URLRequest(url: url)
            request.timeoutInterval = 15
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                status = "GitHub API nie je dostupné alebo vyžaduje prihlásenie."
                return
            }
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let runs = try decoder.decode(GitHubRunsResponse.self, from: data).workflow_runs
            guard let latest = runs.first else {
                status = "Zatiaľ neexistuje žiadny build."
                return
            }
            latestRunURL = latest.html_url
            latestCommit = String(latest.head_sha.prefix(8))
            if latest.status != "completed" {
                status = "Posledný build: " + latest.status + " (" + String(latest.head_sha.prefix(8)) + ")"
            } else if latest.conclusion == "success" {
                status = "Posledný build úspešný (" + String(latest.head_sha.prefix(8)) + "). IPA je dostupná na GitHube po prihlásení."
            } else {
                status = "Posledný build: " + (latest.conclusion ?? "neznámy stav")
            }
        } catch {
            status = "Kontrola GitHubu zlyhala: " + error.localizedDescription
        }
    }
}
