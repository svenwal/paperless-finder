import FileProvider
import Foundation
import PaperlessKit
import os

enum Log { static let ext = Logger(subsystem: "world.walther.paperlessfinder", category: "extension") }

enum PFError {
    static func map(_ error: Error) -> Error {
        guard let e = error as? PaperlessError else { return error }
        let info = [NSLocalizedDescriptionKey: e.localizedDescription]
        switch e {
        case .unauthorized:
            return NSError(domain: NSFileProviderErrorDomain, code: NSFileProviderError.notAuthenticated.rawValue, userInfo: info)
        case .network:
            return NSError(domain: NSFileProviderErrorDomain, code: NSFileProviderError.serverUnreachable.rawValue, userInfo: info)
        case .notFound:
            return NSError(domain: NSFileProviderErrorDomain, code: NSFileProviderError.noSuchItem.rawValue, userInfo: info)
        default:
            return NSError(domain: NSCocoaErrorDomain, code: NSFileWriteNoPermissionError, userInfo: info)
        }
    }
    static let notConfigured = NSError(domain: NSFileProviderErrorDomain, code: NSFileProviderError.notAuthenticated.rawValue,
        userInfo: [NSLocalizedDescriptionKey: "Paperless Finder is not set up yet. Open the Paperless Finder app and enter your server address and API token."])
    static let readOnly = NSError(domain: NSCocoaErrorDomain, code: NSFileWriteNoPermissionError,
        userInfo: [NSLocalizedDescriptionKey: "Paperless Finder is read-only. Only files dropped into the Inbox folder are uploaded."])
}

/// Remembers which identifiers the system already knows so deletions can be reported.
final class ReportedState: @unchecked Sendable {
    static let shared = ReportedState()
    private let lock = NSLock()
    private var ids = Set<String>()
    func replace(with new: Set<String>) -> Set<String> {
        lock.lock(); defer { lock.unlock() }
        let removed = ids.subtracting(new); ids = new; return removed
    }
    var isEmpty: Bool { lock.lock(); defer { lock.unlock() }; return ids.isEmpty }
    func insert(_ id: String) { lock.lock(); ids.insert(id); lock.unlock() }
}

final class FileProviderExtension: NSObject, NSFileProviderReplicatedExtension {
    let domain: NSFileProviderDomain
    private let lock = NSLock()
    private var cached: (key: String, client: PaperlessClient, store: LibraryStore)?

    /// Re-reads the shared settings on every call, so connecting in the app takes effect without restarting the extension.
    private var session: (client: PaperlessClient, store: LibraryStore)? {
        lock.lock(); defer { lock.unlock() }
        guard let s = SharedConfig.serverURL, let url = try? PaperlessClient.normalizedURL(s) else {
            Log.ext.error("no server URL in shared defaults"); SharedConfig.writeDiagnostics(process: "extension-nourl"); return nil
        }
        guard let token = SharedConfig.token, !token.isEmpty else {
            Log.ext.error("no token in keychain"); SharedConfig.writeDiagnostics(process: "extension-notoken"); return nil
        }
        let key = url.absoluteString + "|" + token
        if let c = cached, c.key == key { return (c.client, c.store) }
        let client = PaperlessClient(baseURL: url, token: token)
        let store = LibraryStore(client: client)
        cached = (key, client, store)
        return (client, store)
    }
    var client: PaperlessClient? { session?.client }
    var store: LibraryStore? { session?.store }

    required init(domain: NSFileProviderDomain) {
        self.domain = domain
        super.init()
        SharedConfig.writeDiagnostics(process: "extension-init")
        Log.ext.notice("extension started, configured: \(self.session != nil)")
    }

    func invalidate() {}

    func item(for identifier: NSFileProviderItemIdentifier, request: NSFileProviderRequest,
              completionHandler: @escaping (NSFileProviderItem?, Error?) -> Void) -> Progress {
        let progress = Progress(totalUnitCount: 1)
        if identifier == .rootContainer { completionHandler(PFItem.root, nil); progress.completedUnitCount = 1; return progress }
        guard let store else { completionHandler(nil, PFError.notConfigured); return progress }
        Task {
            do {
                let snap = try await store.snapshot()
                if let n = snap.node(identifier.rawValue) { completionHandler(PFItem(node: n), nil) }
                else { completionHandler(nil, NSError(domain: NSFileProviderErrorDomain, code: NSFileProviderError.noSuchItem.rawValue)) }
            } catch { completionHandler(nil, PFError.map(error)) }
            progress.completedUnitCount = 1
        }
        return progress
    }

    func fetchContents(for itemIdentifier: NSFileProviderItemIdentifier, version requestedVersion: NSFileProviderItemVersion?,
                       request: NSFileProviderRequest,
                       completionHandler: @escaping (URL?, NSFileProviderItem?, Error?) -> Void) -> Progress {
        let progress = Progress(totalUnitCount: 1)
        guard let client, let store else { completionHandler(nil, nil, PFError.notConfigured); return progress }
        guard let docID = NodeID.documentID(of: itemIdentifier.rawValue) else {
            completionHandler(nil, nil, NSError(domain: NSFileProviderErrorDomain, code: NSFileProviderError.noSuchItem.rawValue)); return progress
        }
        Task {
            do {
                let snap = try await store.snapshot()
                guard let node = snap.node(itemIdentifier.rawValue) else { throw PaperlessError.notFound }
                let tmp = try await client.downloadOriginal(documentID: docID)
                // Move into our own temp dir with the proper name so the system keeps the extension.
                let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let dest = dir.appendingPathComponent(node.name)
                try FileManager.default.moveItem(at: tmp, to: dest)
                if let size = (try? FileManager.default.attributesOfItem(atPath: dest.path))?[.size] as? Int { SizeCache.shared.set(docID, size) }
                progress.completedUnitCount = 1
                completionHandler(dest, PFItem(node: node), nil)
            } catch { completionHandler(nil, nil, PFError.map(error)) }
        }
        return progress
    }

    func createItem(basedOn itemTemplate: NSFileProviderItem, fields: NSFileProviderItemFields, contents url: URL?,
                    options: NSFileProviderCreateItemOptions = [], request: NSFileProviderRequest,
                    completionHandler: @escaping (NSFileProviderItem?, NSFileProviderItemFields, Bool, Error?) -> Void) -> Progress {
        let progress = Progress(totalUnitCount: 1)
        let name = itemTemplate.filename
        guard itemTemplate.parentItemIdentifier.rawValue == NodeID.inbox else {
            completionHandler(nil, [], false, PFError.readOnly); return progress
        }
        // Finder litter: pretend success without uploading anything.
        if FileNames.isJunk(name) {
            let item = PFItem(uploadedID: "junk:\(UUID().uuidString)", name: name)
            ReportedState.shared.insert(item.itemIdentifier.rawValue)
            completionHandler(item, [], false, nil); return progress
        }
        guard let url, itemTemplate.contentType != .folder else {
            completionHandler(nil, [], false, NSError(domain: NSCocoaErrorDomain, code: NSFileWriteNoPermissionError,
                userInfo: [NSLocalizedDescriptionKey: "Folders can't be created in the Inbox. Drop files directly into it."])); return progress
        }
        guard let client, let store else { completionHandler(nil, [], false, PFError.notConfigured); return progress }
        Task {
            do {
                if let caps = await store.capabilities, !caps.has(.addDocument) { throw PaperlessError.forbidden(missing: .addDocument) }
                try await client.upload(fileURL: url, filename: name)
                let item = PFItem(uploadedID: "upl:\(UUID().uuidString)", name: name)
                ReportedState.shared.insert(item.itemIdentifier.rawValue)
                progress.completedUnitCount = 1
                completionHandler(item, [], false, nil)
            } catch { completionHandler(nil, [], false, PFError.map(error)) }
        }
        return progress
    }

    func modifyItem(_ item: NSFileProviderItem, baseVersion version: NSFileProviderItemVersion, changedFields: NSFileProviderItemFields,
                    contents newContents: URL?, options: NSFileProviderModifyItemOptions = [], request: NSFileProviderRequest,
                    completionHandler: @escaping (NSFileProviderItem?, NSFileProviderItemFields, Bool, Error?) -> Void) -> Progress {
        // The system also reports harmless metadata updates (e.g. a folder's modification date). Accept those silently,
        // otherwise a refused update leaves an error badge on the folder. Renames, moves and content changes stay refused.
        let harmless: NSFileProviderItemFields = [.contentModificationDate, .creationDate, .lastUsedDate, .extendedAttributes, .tagData, .favoriteRank]
        if newContents == nil, changedFields.subtracting(harmless).isEmpty {
            completionHandler(item, [], false, nil)
        } else {
            completionHandler(nil, [], false, PFError.readOnly)
        }
        return Progress()
    }

    func deleteItem(identifier: NSFileProviderItemIdentifier, baseVersion version: NSFileProviderItemVersion,
                    options: NSFileProviderDeleteItemOptions = [], request: NSFileProviderRequest,
                    completionHandler: @escaping (Error?) -> Void) -> Progress {
        // Uploaded placeholders may be removed locally; real documents are never deleted from the server.
        if identifier.rawValue.hasPrefix("upl:") || identifier.rawValue.hasPrefix("junk:") { completionHandler(nil) }
        else { completionHandler(PFError.readOnly) }
        return Progress()
    }

    func enumerator(for containerItemIdentifier: NSFileProviderItemIdentifier, request: NSFileProviderRequest) throws -> NSFileProviderEnumerator {
        guard let store else { throw PFError.notConfigured }
        return PFEnumerator(container: containerItemIdentifier, store: store)
    }
}
