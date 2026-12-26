import Foundation

public struct Page<T: Decodable & Sendable>: Decodable, Sendable {
    public let count: Int
    public let next: String?
    public let results: [T]
}

public struct NamedObject: Decodable, Sendable, Hashable {
    public let id: Int
    public let name: String
}

public struct PaperlessDocument: Decodable, Sendable, Hashable {
    public let id: Int
    public let title: String
    public let created: String?
    public let modified: String?
    public let originalFileName: String?
    public let correspondent: Int?
    public let documentType: Int?
    public let tags: [Int]

    enum CodingKeys: String, CodingKey {
        case id, title, created, modified, correspondent, tags
        case originalFileName = "original_file_name"
        case documentType = "document_type"
    }

    /// "yyyy" from the created date (ISO date or datetime), if any.
    public var createdYear: String? {
        guard let created, created.count >= 4 else { return nil }
        return String(created.prefix(4))
    }
}

public struct DocumentMetadata: Decodable, Sendable {
    public let originalSize: Int?
    public let originalMimeType: String?
    public let originalFilename: String?

    enum CodingKeys: String, CodingKey {
        case originalSize = "original_size"
        case originalMimeType = "original_mime_type"
        case originalFilename = "original_filename"
    }
}

struct UISettings: Decodable {
    let permissions: [String]?
    let user: UIUser?
    struct UIUser: Decodable {
        let isSuperuser: Bool?
        enum CodingKeys: String, CodingKey { case isSuperuser = "is_superuser" }
    }
}

public struct Capabilities: Sendable, Equatable {
    public var granted: Set<PaperlessPermission>
    public init(granted: Set<PaperlessPermission>) { self.granted = granted }
    public func has(_ p: PaperlessPermission) -> Bool { granted.contains(p) }
    public var missing: [PaperlessPermission] { PaperlessPermission.allCases.filter { !granted.contains($0) } }
    public static let all = Capabilities(granted: Set(PaperlessPermission.allCases))
}
