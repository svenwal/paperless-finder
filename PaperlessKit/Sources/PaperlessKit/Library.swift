import Foundation

/// One entry of the virtual tree shown in Finder.
public struct Node: Sendable, Hashable, Codable {
    public enum Kind: String, Sendable, Codable { case folder, document }
    public let id: String          // item identifier
    public let parentID: String    // "root" for top level
    public let name: String
    public let kind: Kind
    public let documentID: Int?
    public let created: Date?
    public let modified: Date?
    public var writable: Bool = false   // true only for Inbox
}

public enum NodeID {
    public static let root = "root"
    public static let inbox = "cat:inbox"
    public static func doc(_ id: Int, parent: String) -> String { "doc:\(id)@\(parent)" }
    public static func documentID(of id: String) -> Int? {
        guard id.hasPrefix("doc:"), let at = id.firstIndex(of: "@") else { return nil }
        return Int(id[id.index(id.startIndex, offsetBy: 4)..<at])
    }
}

/// Immutable in-memory picture of the library tree at one point in time.
public struct Snapshot: Sendable {
    public let version: Int
    public let capabilities: Capabilities
    public let nodes: [String: Node]
    public let children: [String: [String]]

    public func node(_ id: String) -> Node? { nodes[id] }
    public func childNodes(of id: String) -> [Node] {
        (children[id] ?? []).compactMap { nodes[$0] }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

public enum TreeBuilder {
    static let isoDay: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); return f
    }()
    static func parse(_ s: String?) -> Date? {
        guard let s else { return nil }
        if let d = ISO8601DateFormatter().date(from: s) { return d }
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        return isoDay.date(from: String(s.prefix(10)))
    }

    public static func build(version: Int, capabilities: Capabilities,
                             correspondents: [NamedObject], tags: [NamedObject], types: [NamedObject],
                             documents: [PaperlessDocument]) -> Snapshot {
        var nodes: [String: Node] = [:]
        var children: [String: [String]] = [:]

        func addFolder(_ id: String, parent: String, name: String, writable: Bool = false) {
            nodes[id] = Node(id: id, parentID: parent, name: FileNames.sanitize(name), kind: .folder, documentID: nil, created: nil, modified: nil, writable: writable)
            children[parent, default: []].append(id)
        }
        func addDoc(_ d: PaperlessDocument, parent: String) {
            let id = NodeID.doc(d.id, parent: parent)
            let name = FileNames.documentName(id: d.id, title: d.title, created: d.created, originalFileName: d.originalFileName)
            nodes[id] = Node(id: id, parentID: parent, name: name, kind: .document, documentID: d.id, created: parse(d.created), modified: parse(d.modified))
            children[parent, default: []].append(id)
        }

        let canDocs = capabilities.has(.viewDocument)
        func category(_ id: String, _ name: String, enabled: Bool) { if enabled { addFolder(id, parent: NodeID.root, name: name) } }
        category("cat:corr", "Correspondents", enabled: canDocs && capabilities.has(.viewCorrespondent))
        category("cat:tag", "Tags", enabled: canDocs && capabilities.has(.viewTag))
        category("cat:type", "Document types", enabled: canDocs && capabilities.has(.viewDocumentType))
        category("cat:year", "Years", enabled: canDocs)
        addFolder(NodeID.inbox, parent: NodeID.root, name: "Inbox", writable: capabilities.has(.addDocument))

        guard canDocs else { return Snapshot(version: version, capabilities: capabilities, nodes: nodes, children: children) }

        if capabilities.has(.viewCorrespondent) { for c in correspondents { addFolder("corr:\(c.id)", parent: "cat:corr", name: c.name) } }
        if capabilities.has(.viewTag) { for t in tags { addFolder("tag:\(t.id)", parent: "cat:tag", name: t.name) } }
        if capabilities.has(.viewDocumentType) { for t in types { addFolder("type:\(t.id)", parent: "cat:type", name: t.name) } }

        var years = Set<String>()
        for d in documents {
            if let c = d.correspondent, nodes["corr:\(c)"] != nil { addDoc(d, parent: "corr:\(c)") }
            for t in d.tags where nodes["tag:\(t)"] != nil { addDoc(d, parent: "tag:\(t)") }
            if let t = d.documentType, nodes["type:\(t)"] != nil { addDoc(d, parent: "type:\(t)") }
            if let y = d.createdYear {
                if years.insert(y).inserted { addFolder("year:\(y)", parent: "cat:year", name: y) }
                addDoc(d, parent: "year:\(y)")
            }
        }
        return Snapshot(version: version, capabilities: capabilities, nodes: nodes, children: children)
    }
}

/// Loads and caches snapshots (short TTL so Finder's constant re-listing doesn't hammer the API).
public actor LibraryStore {
    private let client: PaperlessClient
    private let ttl: TimeInterval
    private var current: Snapshot?
    private var loadedAt: Date = .distantPast
    private var version = 0
    private var inflight: Task<Snapshot, Error>?
    private var forcedCapabilities: Capabilities?

    public init(client: PaperlessClient, ttl: TimeInterval = 45) { self.client = client; self.ttl = ttl }

    public func snapshot(forceRefresh: Bool = false) async throws -> Snapshot {
        if !forceRefresh, let s = current, Date().timeIntervalSince(loadedAt) < ttl { return s }
        if let t = inflight { return try await t.value }
        let task = Task { try await self.load() }
        inflight = task
        defer { inflight = nil }
        return try await task.value
    }

    public func recheckPermissions() async throws -> Snapshot {
        forcedCapabilities = nil
        return try await snapshot(forceRefresh: true)
    }

    public var capabilities: Capabilities? { current?.capabilities }

    private func load() async throws -> Snapshot {
        let caps = try await client.probeCapabilities()
        guard caps.has(.viewDocument) else { throw PaperlessError.forbidden(missing: .viewDocument) }
        async let corr: [NamedObject] = caps.has(.viewCorrespondent) ? client.correspondents() : []
        async let tags: [NamedObject] = caps.has(.viewTag) ? client.tags() : []
        async let types: [NamedObject] = caps.has(.viewDocumentType) ? client.documentTypes() : []
        async let docs = client.documents()
        let next = Int(Date().timeIntervalSince1970 * 1000)   // unique across extension restarts, so anchors never collide
        var snap = TreeBuilder.build(version: next, capabilities: caps, correspondents: try await corr, tags: try await tags, types: try await types, documents: try await docs)
        if let cur = current, cur.nodes == snap.nodes, cur.capabilities == snap.capabilities {
            snap = cur            // nothing changed: keep the version so Finder isn't told about phantom changes
        } else {
            version = next
        }
        current = snap; loadedAt = Date()
        return snap
    }
}
