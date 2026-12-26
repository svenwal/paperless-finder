import FileProvider
import PaperlessKit

final class PFEnumerator: NSObject, NSFileProviderEnumerator {
    private let container: NSFileProviderItemIdentifier
    private let store: LibraryStore

    init(container: NSFileProviderItemIdentifier, store: LibraryStore) {
        self.container = container; self.store = store
    }

    func invalidate() {}

    func enumerateItems(for observer: NSFileProviderEnumerationObserver, startingAt page: NSFileProviderPage) {
        if container == .workingSet { observer.finishEnumerating(upTo: nil); return }
        Task {
            do {
                let snap = try await store.snapshot()
                let parent = container == .rootContainer ? NodeID.root : container.rawValue
                let items = snap.childNodes(of: parent)
                Log.ext.notice("enumerateItems \(self.container.rawValue, privacy: .public): \(items.count) items")
                observer.didEnumerate(items.map { PFItem(node: $0) })
                observer.finishEnumerating(upTo: nil)
            } catch { observer.finishEnumeratingWithError(PFError.map(error)) }
        }
    }

    func enumerateChanges(for observer: NSFileProviderChangeObserver, from anchor: NSFileProviderSyncAnchor) {
        Task {
            do {
                let snap = try await store.snapshot()
                let newAnchor = NSFileProviderSyncAnchor(Data("\(snap.version)".utf8))
                if String(data: anchor.rawValue, encoding: .utf8) == "\(snap.version)" {
                    observer.finishEnumeratingChanges(upTo: newAnchor, moreComing: false); return
                }
                let removed = ReportedState.shared.replace(with: Set(snap.nodes.keys))
                observer.didDeleteItems(withIdentifiers: removed.map { NSFileProviderItemIdentifier($0) })
                Log.ext.notice("enumerateChanges: \(snap.nodes.count) items, \(removed.count) removed")
                observer.didUpdate(snap.nodes.values.map { PFItem(node: $0) })
                observer.finishEnumeratingChanges(upTo: newAnchor, moreComing: false)
            } catch { observer.finishEnumeratingWithError(PFError.map(error)) }
        }
    }

    func currentSyncAnchor(completionHandler: @escaping (NSFileProviderSyncAnchor?) -> Void) {
        Task {
            // Nothing reported yet: hand out a baseline anchor so the first enumerateChanges delivers the whole tree.
            if ReportedState.shared.isEmpty { completionHandler(NSFileProviderSyncAnchor(Data("0".utf8))) }
            else if let snap = try? await store.snapshot() { completionHandler(NSFileProviderSyncAnchor(Data("\(snap.version)".utf8))) }
            else { completionHandler(nil) }
        }
    }
}
