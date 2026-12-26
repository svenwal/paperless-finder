import SwiftUI
import PaperlessKit

struct SettingsView: View {
    @EnvironmentObject var model: AppModel

    private var connected: Bool { model.capabilities?.has(.viewDocument) == true }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                header
                card(title: "Paperless-ngx server", icon: "server.rack") { serverForm }
                if let caps = model.capabilities { card(title: "Token permissions", icon: "key.fill") { permissions(caps) } }
                if let message = model.message { banner(message) }
                Text("Documents appear in Finder under “Paperless”. Files dropped into Inbox are uploaded to Paperless.")
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .padding(24)
        }
        .frame(width: 520)
        .frame(minHeight: 480)
        .background(.background)
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 16) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable().frame(width: 72, height: 72)
            VStack(alignment: .leading, spacing: 4) {
                Text("Paperless Finder").font(.title.weight(.semibold))
                statusPill
            }
            Spacer()
            if connected {
                Button { model.openInFinder() } label: { Label("Open in Finder", systemImage: "folder") }
                    .buttonStyle(.borderedProminent).controlSize(.large)
            }
        }
    }

    private var statusPill: some View {
        HStack(spacing: 6) {
            Circle().fill(connected ? Color.green : Color.secondary).frame(width: 8, height: 8)
            Text(model.busy ? "Connecting…" : connected ? "Connected" : "Not connected")
                .font(.subheadline).foregroundStyle(.secondary)
        }
    }

    // MARK: Cards

    private func card<Content: View>(title: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: icon).font(.headline)
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.primary.opacity(0.08)))
    }

    private var serverForm: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Server address", text: $model.serverURL, prompt: Text("https://paperless.example.com"))
                .textFieldStyle(.roundedBorder)
            SecureField("API token", text: $model.token, prompt: Text("Paperless → My Profile → API Auth Token"))
                .textFieldStyle(.roundedBorder)
            HStack {
                Button(connected ? "Reconnect" : "Connect") { Task { await model.connect() } }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(model.busy || model.serverURL.isEmpty || model.token.isEmpty)
                if connected { Button("Disconnect", role: .destructive) { Task { await model.disconnect() } } }
                if model.busy { ProgressView().controlSize(.small) }
                Spacer()
            }
        }
    }

    private func permissions(_ caps: Capabilities) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(PaperlessPermission.allCases, id: \.self) { p in
                HStack(spacing: 10) {
                    Image(systemName: caps.has(p) ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .foregroundStyle(caps.has(p) ? Color.green : Color.red)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(p.displayName)
                        Text(purpose(of: p)).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            Button { Task { await model.recheck() } } label: { Label("Re-check permissions", systemImage: "arrow.clockwise") }
                .disabled(model.busy).padding(.top, 4)
        }
    }

    private func purpose(of p: PaperlessPermission) -> String {
        switch p {
        case .viewDocument: return "Browse and open documents"
        case .addDocument: return "Drop files into the Inbox folder to upload them (Paperless permission “Add Document”)"
        case .viewTag: return "Show the Tags folder"
        case .viewCorrespondent: return "Show the Correspondents folder"
        case .viewDocumentType: return "Show the Document types folder"
        }
    }

    private func banner(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: model.isError ? "exclamationmark.triangle.fill" : "checkmark.seal.fill")
                .foregroundStyle(model.isError ? Color.orange : Color.green)
            Text(text).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12).fill((model.isError ? Color.orange : Color.green).opacity(0.12)))
    }
}
