import FileProvider
import UniformTypeIdentifiers
import PaperlessKit

/// Real file sizes learned from downloads. Until a document was downloaded once we only know a placeholder.
final class SizeCache: @unchecked Sendable {
    static let shared = SizeCache()
    private let lock = NSLock()
    private var sizes: [Int: Int] = [:]
    func get(_ id: Int) -> Int? { lock.lock(); defer { lock.unlock() }; return sizes[id] }
    func set(_ id: Int, _ size: Int) { lock.lock(); sizes[id] = size; lock.unlock() }
}

final class PFItem: NSObject, NSFileProviderItem {
    private let node: Node?
    private let id: NSFileProviderItemIdentifier
    private let parent: NSFileProviderItemIdentifier
    private let name: String
    private let isFolder: Bool
    private let writable: Bool
    private let version: Data
    private let size: Int?

    /// Root container.
    static let root = PFItem(root: true)

    private init(root: Bool) {
        node = nil; id = .rootContainer; parent = .rootContainer; name = "Paperless"
        isFolder = true; writable = false; version = Data("root".utf8); size = nil
    }

    init(node: Node) {
        self.node = node
        id = NSFileProviderItemIdentifier(node.id)
        parent = node.parentID == NodeID.root ? .rootContainer : NSFileProviderItemIdentifier(node.parentID)
        name = node.name
        isFolder = node.kind == .folder
        writable = node.writable
        version = Data(("v2:" + (node.modified.map { String($0.timeIntervalSince1970) } ?? "0")).utf8)
        // A size of 0 would make macOS treat the file as empty and never call fetchContents, so use a placeholder.
        size = node.kind == .document ? (node.documentID.flatMap { SizeCache.shared.get($0) } ?? 1) : nil
    }

    /// Freshly uploaded file in the Inbox (disappears once Paperless has consumed it).
    init(uploadedID: String, name: String) {
        node = nil; id = NSFileProviderItemIdentifier(uploadedID); parent = NSFileProviderItemIdentifier(NodeID.inbox)
        self.name = name; isFolder = false; writable = false; version = Data("upload".utf8); size = 1
    }

    var itemIdentifier: NSFileProviderItemIdentifier { id }
    var parentItemIdentifier: NSFileProviderItemIdentifier { parent }
    var filename: String { name }
    var contentType: UTType {
        isFolder ? .folder : (UTType(filenameExtension: (name as NSString).pathExtension) ?? .data)
    }
    var capabilities: NSFileProviderItemCapabilities {
        if isFolder { return writable ? [.allowsReading, .allowsContentEnumerating, .allowsAddingSubItems] : [.allowsReading, .allowsContentEnumerating] }
        return [.allowsReading]
    }
    var documentSize: NSNumber? { size.map { NSNumber(value: $0) } }
    var creationDate: Date? { node?.created }
    var contentModificationDate: Date? { node?.modified }
    var itemVersion: NSFileProviderItemVersion { NSFileProviderItemVersion(contentVersion: version, metadataVersion: version) }
}
