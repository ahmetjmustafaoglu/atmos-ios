import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking // URLSession on Linux
#endif

/// The smallest thing the data layer needs from the network: send a request, get bytes and a
/// status code back. A protocol, so tests can replay the recorded API responses without a
/// network, on any platform.
protocol HTTPClient: Sendable {
    func get(_ url: URL) async throws -> HTTPResponse
}

/// What the data layer needs from an HTTP answer.
struct HTTPResponse: Sendable, Equatable {
    let data: Data
    let statusCode: Int
    /// The `Retry-After` header, if the server sent one (with 429 "Too Many Requests").
    var retryAfter: String?
}

/// The real client, on `URLSession`, with the rules from API_CONTRACT §4.
struct URLSessionHTTPClient: HTTPClient {
    private let session: URLSession
    private let userAgent: String

    init(userAgent: String) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15 // read timeout
        configuration.timeoutIntervalForResource = 30
        session = URLSession(configuration: configuration)
        self.userAgent = userAgent
    }

    func get(_ url: URL) async throws -> HTTPResponse {
        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        let http = response as? HTTPURLResponse
        return HTTPResponse(
            data: data,
            statusCode: http?.statusCode ?? 0,
            retryAfter: http?.value(forHTTPHeaderField: "Retry-After")
        )
    }
}

/// Retries network errors, HTTP 5xx and HTTP 429 with exponential back-off: wait `baseDelay`,
/// then twice that (API_CONTRACT §4). For 429 "Too Many Requests" it waits the server's
/// `Retry-After` instead, when given and at most 10 s (ADR-0010). Every other HTTP 4xx is
/// **not** retried: our request is wrong, and sending it again will not help. Cancellation is
/// never retried.
struct RetryingHTTPClient: HTTPClient {
    private let wrapped: any HTTPClient
    private let maxRetries: Int
    private let baseDelay: Duration
    private let sleep: @Sendable (Duration) async throws -> Void

    init(
        wrapping wrapped: any HTTPClient,
        maxRetries: Int = 2,
        baseDelay: Duration = .seconds(1),
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.wrapped = wrapped
        self.maxRetries = maxRetries
        self.baseDelay = baseDelay
        self.sleep = sleep
    }

    func get(_ url: URL) async throws -> HTTPResponse {
        var attempt = 0
        while true {
            let backOff = baseDelay * (1 << attempt)
            var wait = backOff
            do {
                let response = try await wrapped.get(url)
                guard let delay = Self.retryDelay(for: response, backOff: backOff), attempt < maxRetries else {
                    return response
                }
                wait = delay
            } catch let error as URLError where error.code != .cancelled && attempt < maxRetries {
                // a network error: retry below, after the back-off
            }
            try await sleep(wait)
            attempt += 1
        }
    }

    /// The longest `Retry-After` the app waits for: longer, and the user hears "try later" now.
    static let maxRetryAfter: Duration = .seconds(10)

    /// How long to wait before retrying `response`, or nil when it must not be retried:
    /// HTTP 5xx → `backOff`; HTTP 429 → `Retry-After` seconds if given and at most 10 s (longer:
    /// nil), or `backOff` without the header or with a date; anything else → nil.
    static func retryDelay(for response: HTTPResponse, backOff: Duration) -> Duration? {
        if response.statusCode >= 500 { return backOff }
        guard response.statusCode == 429 else { return nil }
        let header = (response.retryAfter ?? "").trimmingCharacters(in: .whitespaces)
        guard !header.isEmpty, header.allSatisfy({ $0.isASCII && $0.isNumber }) else { return backOff }
        guard let seconds = Int(header) else { return nil } // too large to be a short wait
        let wait = Duration.seconds(seconds)
        return wait <= maxRetryAfter ? wait : nil
    }
}
