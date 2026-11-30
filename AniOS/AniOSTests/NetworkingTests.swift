import XCTest
@testable import AniOS

private struct StubClient: HTTPFetching {
    let handler: @Sendable (URLRequest) throws -> (Data, HTTPURLResponse)

    func fetch(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        try handler(request)
    }
}

private func response(for url: URL, status: Int) -> HTTPURLResponse {
    HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/2", headerFields: nil)!
}

final class NetworkingTests: XCTestCase {
    func testSearchBuildsDocumentedQuery() async throws {
        let captured = LockedBox<URLRequest?>(nil)
        let client = StubClient { request in
            captured.value = request
            let url = request.url!
            return (Data(Fixtures.search.utf8), response(for: url, status: 200))
        }
        let api = AniAPI(client: client)

        _ = try await api.search(query: "  frieren  ", page: 2, limit: 10)

        let request = try XCTUnwrap(captured.value)
        let components = try XCTUnwrap(URLComponents(url: request.url!, resolvingAgainstBaseURL: false))
        XCTAssertEqual(components.path, "/api/partner/v1/titles")
        let items = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value) })
        XCTAssertEqual(items["q"], "frieren")
        XCTAssertEqual(items["page"], "2")
        XCTAssertEqual(items["limit"], "10")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), "application/json")
    }

    func testSearchRejectsTooShortQueryWithoutNetworkCall() async {
        let client = StubClient { _ in
            XCTFail("No request should be made for a one-character query")
            return (Data(), response(for: URL(string: "https://ani.pm")!, status: 500))
        }
        let api = AniAPI(client: client)
        do {
            _ = try await api.search(query: "a", page: 1, limit: 10)
            XCTFail("Expected a validation error")
        } catch let error as APIError {
            XCTAssertEqual(error, .http(status: 400, code: "invalid-query", message: "Type at least two characters."))
        } catch {
            XCTFail("Unexpected error \(error)")
        }
    }

    func testHTTPErrorCarriesServerCodeAndMessage() async {
        let client = StubClient { request in
            (Data(Fixtures.errorBody.utf8), response(for: request.url!, status: 404))
        }
        let api = AniAPI(client: client)
        do {
            _ = try await api.title(anilistId: 999_999_999)
            XCTFail("Expected failure")
        } catch let error as APIError {
            XCTAssertEqual(error, .http(status: 404, code: "title-not-found", message: "No available title has that id."))
            XCTAssertEqual(error.errorDescription, "No available title has that id.")
            XCTAssertFalse(error.isRetryable)
        } catch {
            XCTFail("Unexpected error \(error)")
        }
    }

    func testDecodingFailureIsReported() async {
        let client = StubClient { request in
            (Data("{\"data\":{\"unexpected\":true}}".utf8), response(for: request.url!, status: 200))
        }
        let api = AniAPI(client: client)
        do {
            _ = try await api.title(anilistId: 1)
            XCTFail("Expected failure")
        } catch let error as APIError {
            guard case .decoding = error else { return XCTFail("Expected .decoding, got \(error)") }
            XCTAssertTrue(error.isRetryable)
        } catch {
            XCTFail("Unexpected error \(error)")
        }
    }

    func testURLErrorMapping() {
        XCTAssertEqual(APIError.map(URLError(.notConnectedToInternet)), .offline)
        XCTAssertEqual(APIError.map(URLError(.timedOut)), .timedOut)
        XCTAssertEqual(APIError.map(URLError(.cancelled)), .cancelled)
        XCTAssertEqual(APIError.map(URLError(.cannotFindHost)), .transport("Could not connect to Ani.pm."))
        if case .transport = APIError.map(URLError(.badServerResponse)) {} else {
            XCTFail("Expected transport error")
        }
    }

    func testRetryability() {
        XCTAssertTrue(APIError.http(status: 503, code: nil, message: nil).isRetryable)
        XCTAssertTrue(APIError.http(status: 429, code: nil, message: nil).isRetryable)
        XCTAssertFalse(APIError.http(status: 404, code: nil, message: nil).isRetryable)
        XCTAssertFalse(APIError.invalidURL.isRetryable)
    }
}

/// Minimal thread-safe box for capturing values from a Sendable closure.
final class LockedBox<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Value

    init(_ value: Value) { stored = value }

    var value: Value {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set { lock.lock(); stored = newValue; lock.unlock() }
    }
}
