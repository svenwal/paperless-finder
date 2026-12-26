import Foundation

public enum FileNames {
    /// Replaces characters that Finder/POSIX dislike and normalises to NFC.
    public static func sanitize(_ s: String) -> String {
        var out = s.precomposedStringWithCanonicalMapping
        for ch in ["/", ":", "\0"] { out = out.replacingOccurrences(of: ch, with: "-") }
        out = out.trimmingCharacters(in: .whitespacesAndNewlines)
        while out.hasPrefix(".") { out.removeFirst() }
        return out.isEmpty ? "Untitled" : String(out.prefix(120))
    }

    /// "<date> <title> (#id).<ext>" – always unique through the id.
    public static func documentName(id: Int, title: String, created: String?, originalFileName: String?) -> String {
        let ext = (originalFileName as NSString?)?.pathExtension ?? ""
        let date = created.map { String($0.prefix(10)) } ?? ""
        let base = sanitize([date, title].filter { !$0.isEmpty }.joined(separator: " "))
        return ext.isEmpty ? "\(base) (#\(id))" : "\(base) (#\(id)).\(ext)"
    }

    /// Finder litter that must never reach the server.
    public static func isJunk(_ name: String) -> Bool {
        name == ".DS_Store" || name.hasPrefix("._") || name == ".localized" || name.hasPrefix(".Trash")
    }
}
