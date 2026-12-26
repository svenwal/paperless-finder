import Foundation

/// Permissions of the Paperless user behind the API token that this app cares about.
public enum PaperlessPermission: String, CaseIterable, Sendable {
    case viewDocument = "view_document"
    case addDocument = "add_document"
    case viewTag = "view_tag"
    case viewCorrespondent = "view_correspondent"
    case viewDocumentType = "view_documenttype"

    /// Label in the app's permission checklist.
    public var displayName: String {
        self == .addDocument ? "Upload to Inbox" : paperlessName
    }

    /// The permission's name as shown in Paperless under Settings → Users & Groups.
    public var paperlessName: String {
        switch self {
        case .viewDocument: return "View Document"
        case .addDocument: return "Add Document"
        case .viewTag: return "View Tag"
        case .viewCorrespondent: return "View Correspondent"
        case .viewDocumentType: return "View Document Type"
        }
    }
}

public enum PaperlessError: Error, Equatable, Sendable {
    case invalidURL
    case unauthorized
    case forbidden(missing: PaperlessPermission?)
    case notFound
    case rejected(String)   // HTTP 400 with the server's explanation
    case server(status: Int)
    case network(String)
    case decoding(String)
}

extension PaperlessError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "The server address is not a valid URL. Use something like https://paperless.example.com"
        case .unauthorized:
            return "Token invalid or revoked – create a new one in Paperless under My Profile → API Auth Token and paste it in the Paperless Finder settings."
        case .forbidden(let missing?):
            return Self.fixHint(for: missing)
        case .forbidden(nil):
            return "Your API token is not allowed to do this. In Paperless go to Settings → Users & Groups and grant the user the required permission, then click “Re-check permissions”."
        case .rejected(let detail):
            let lower = detail.lowercased()
            if lower.contains("not supported") || lower.contains("mime") || lower.contains("file type") {
                return "Paperless rejected this file: \(detail) Paperless only accepts file types it can consume (PDF, images, plain text). Office files such as .xlsx or .docx need Tika and Gotenberg enabled on the server."
            }
            return "Paperless rejected the request: \(detail)"
        case .notFound:
            return "Not found on the Paperless server (the document may have been deleted or moved)."
        case .server(let status):
            return "The Paperless server returned an error (HTTP \(status)). Try again later."
        case .network(let message):
            return "Could not reach the Paperless server: \(message)"
        case .decoding(let message):
            return "Unexpected response from the server (is this a Paperless-ngx URL?): \(message)"
        }
    }

    public static func fixHint(for permission: PaperlessPermission) -> String {
        let how = "In Paperless go to Settings → Users & Groups, give this user the permission “\(permission.paperlessName)” (or add the user to a group that has it), then click “Re-check permissions” in Paperless Finder. No new token is needed."
        switch permission {
        case .addDocument:
            return "Your API token is read-only: it can't upload documents. Reading still works. To enable uploads: \(how)"
        default:
            return "Your API token lacks the permission “\(permission.paperlessName)”, so this part of your library can't be shown. \(how)"
        }
    }
}
