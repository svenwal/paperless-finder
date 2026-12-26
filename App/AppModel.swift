import Foundation
import FileProvider
import PaperlessKit
import AppKit

@MainActor
final class AppModel: ObservableObject {
    @Published var serverURL = SharedConfig.serverURL ?? ""
    @Published var token = SharedConfig.token ?? ""
    @Published var capabilities: Capabilities?
    @Published var message: String?
    @Published var isError = false
    @Published var busy = false
    private var timer: Timer?

    init() {
        if !serverURL.isEmpty, !token.isEmpty { Task { await connect(silent: true) } }
    }

    private var domain: NSFileProviderDomain {
        NSFileProviderDomain(identifier: NSFileProviderDomainIdentifier(SharedConfig.domainID), displayName: "Paperless")
    }

    func connect(silent: Bool = false) async {
        busy = true; defer { busy = false }
        do {
            let url = try PaperlessClient.normalizedURL(serverURL)
            let client = PaperlessClient(baseURL: url, token: token.trimmingCharacters(in: .whitespacesAndNewlines))
            let caps = try await client.probeCapabilities()
            capabilities = caps
            SharedConfig.serverURL = url.absoluteString
            SharedConfig.token = token.trimmingCharacters(in: .whitespacesAndNewlines)
            SharedConfig.writeDiagnostics(process: "app-after-save")
            try await NSFileProviderManager.add(domain)
            signal()
            startPolling()
            if !caps.has(.viewDocument) {
                report(PaperlessError.fixHint(for: .viewDocument), error: true)
            } else if !caps.has(.addDocument) {
                report(PaperlessError.fixHint(for: .addDocument), error: true)
            } else if !silent {
                report("Connected. “Paperless” now appears in the Finder sidebar.", error: false)
            }
        } catch {
            capabilities = nil
            report(error.localizedDescription, error: true)
        }
    }

    /// Re-reads the token's permissions (e.g. after granting a missing one in Paperless) – no new token needed.
    func recheck() async { await connect() }

    func disconnect() async {
        timer?.invalidate()
        do { try await NSFileProviderManager.remove(domain) } catch { report(error.localizedDescription, error: true) }
        SharedConfig.token = nil; SharedConfig.serverURL = nil
        token = ""; capabilities = nil; report("Disconnected.", error: false)
    }

    private func report(_ text: String, error: Bool) { message = text; isError = error }

    func openInFinder() {
        guard let manager = NSFileProviderManager(for: domain) else { return }
        manager.getUserVisibleURL(for: .rootContainer) { url, _ in
            if let url { DispatchQueue.main.async { NSWorkspace.shared.open(url) } }
        }
    }

    func signal() {
        guard let manager = NSFileProviderManager(for: domain) else { return }
        // Clears the "signed out" banner in Finder once credentials are saved.
        manager.signalErrorResolved(NSFileProviderError(.notAuthenticated)) { _ in }
        manager.signalEnumerator(for: .workingSet) { _ in }
    }

    private func startPolling() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.signal() }
        }
    }
}
