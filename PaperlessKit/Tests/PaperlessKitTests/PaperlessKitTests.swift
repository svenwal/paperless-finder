import XCTest
@testable import PaperlessKit

final class MockProtocol: URLProtocol {
    nonisolated(unsafe) static var handler: ((URLRequest) -> (Int, Data))?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let (status, data) = Self.handler!(request)
        let resp = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: resp, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

final class PaperlessKitTests: XCTestCase {
    func client() -> PaperlessClient {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.protocolClasses = [MockProtocol.self]
        return PaperlessClient(baseURL: URL(string: "https://p.example")!, token: "t", session: URLSession(configuration: cfg))
    }

    func testSanitizeAndNFC() {
        XCTAssertEqual(FileNames.sanitize("a/b:c"), "a-b-c")
        XCTAssertEqual(FileNames.sanitize("Mu\u{0308}ller"), "Müller")
        XCTAssertEqual(FileNames.sanitize("..."), "Untitled")
    }

    func testDocumentName() {
        XCTAssertEqual(FileNames.documentName(id: 7, title: "Rechnung", created: "2026-03-01", originalFileName: "x.pdf"),
                       "2026-03-01 Rechnung (#7).pdf")
    }

    func testJunk() {
        XCTAssertTrue(FileNames.isJunk(".DS_Store"))
        XCTAssertTrue(FileNames.isJunk("._foo"))
        XCTAssertFalse(FileNames.isJunk("foo.pdf"))
    }

    func testPermissionsFromUISettings() async throws {
        MockProtocol.handler = { _ in (200, #"{"permissions":["documents.view_document","documents.view_tag"]}"#.data(using: .utf8)!) }
        let caps = try await client().probeCapabilities()
        XCTAssertTrue(caps.has(.viewDocument))
        XCTAssertFalse(caps.has(.addDocument))
        XCTAssertTrue(caps.missing.contains(.addDocument))
    }

    func testUnauthorized() async {
        MockProtocol.handler = { _ in (401, Data()) }
        do { _ = try await client().probeCapabilities(); XCTFail() }
        catch { XCTAssertEqual(error as? PaperlessError, .unauthorized) }
    }

    func testUploadForbiddenMessage() async throws {
        MockProtocol.handler = { _ in (403, Data()) }
        let f = FileManager.default.temporaryDirectory.appendingPathComponent("u.pdf")
        try Data("x".utf8).write(to: f)
        do { try await client().upload(fileURL: f, filename: "u.pdf"); XCTFail() }
        catch {
            XCTAssertEqual(error as? PaperlessError, .forbidden(missing: .addDocument))
            XCTAssertTrue(error.localizedDescription.contains("read-only"))
            XCTAssertTrue(error.localizedDescription.contains("Add Document"))
        }
    }

    func testPagination() async throws {
        var n = 0
        MockProtocol.handler = { _ in
            n += 1
            return n == 1
              ? (200, #"{"count":2,"next":"http://internal/api/tags/?page=2","results":[{"id":1,"name":"a"}]}"#.data(using: .utf8)!)
              : (200, #"{"count":2,"next":null,"results":[{"id":2,"name":"b"}]}"#.data(using: .utf8)!)
        }
        let tags = try await client().tags()
        XCTAssertEqual(tags.map(\.id), [1, 2])
    }

    func testNormalizedURL() throws {
        XCTAssertEqual(try PaperlessClient.normalizedURL("paperless.example.com/").absoluteString, "https://paperless.example.com")
    }
}

final class TreeTests: XCTestCase {
    func doc(_ id: Int, corr: Int?, tags: [Int]) -> PaperlessDocument {
        try! JSONDecoder().decode(PaperlessDocument.self, from: """
        {"id":\(id),"title":"T\(id)","created":"2026-03-01T00:00:00+01:00","modified":"2026-03-02T10:00:00Z","original_file_name":"f.pdf","correspondent":\(corr.map(String.init) ?? "null"),"document_type":null,"tags":\(tags)}
        """.data(using: .utf8)!)
    }

    func testBuildAndReadOnlyDegradation() {
        let docs = [doc(1, corr: 10, tags: [5]), doc(2, corr: nil, tags: [])]
        let full = TreeBuilder.build(version: 1, capabilities: .all, correspondents: [.init(id: 10, name: "Telekom")], tags: [.init(id: 5, name: "Steuer")], types: [], documents: docs)
        XCTAssertEqual(full.childNodes(of: "corr:10").count, 1)
        XCTAssertEqual(full.childNodes(of: "tag:5").count, 1)
        XCTAssertEqual(full.childNodes(of: "year:2026").count, 2)
        XCTAssertTrue(full.node(NodeID.inbox)!.writable)

        var caps = Capabilities.all; caps.granted.remove(.addDocument); caps.granted.remove(.viewTag)
        let ro = TreeBuilder.build(version: 2, capabilities: caps, correspondents: [.init(id: 10, name: "Telekom")], tags: [.init(id: 5, name: "Steuer")], types: [], documents: docs)
        XCTAssertFalse(ro.node(NodeID.inbox)!.writable)
        XCTAssertNil(ro.node("cat:tag"))
        XCTAssertEqual(NodeID.documentID(of: "doc:42@corr:3"), 42)
    }
}

final class RejectionTests: XCTestCase {
    func testReadableDetail() {
        let body = #"{"document":["File type application/vnd.ms-excel not supported"]}"#.data(using: .utf8)
        let msg = PaperlessError.rejected(PaperlessClient.readableDetail(body)).localizedDescription
        XCTAssertTrue(msg.contains("not supported"))
        XCTAssertTrue(msg.contains("Tika"))
    }
}
