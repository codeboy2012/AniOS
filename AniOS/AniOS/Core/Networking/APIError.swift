import Foundation

/// Every failure the UI has to explain, in the terms a viewer understands.
enum APIError: LocalizedError, Equatable {
    case invalidURL
    case offline
    case timedOut
    case transport(String)
    case http(status: Int, code: String?, message: String?)
    case decoding(String)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Ani.pm could not be reached."
        case .offline:
            return "You appear to be offline."
        case .timedOut:
            return "Ani.pm took too long to answer."
        case let .transport(detail):
            return detail
        case let .http(status, code, message):
            if let message, !message.isEmpty { return message }
            if let code { return "Ani.pm refused the request (\(code))." }
            return "Ani.pm answered with HTTP \(status)."
        case .decoding:
            return "Ani.pm sent a response AniOS could not read."
        case .cancelled:
            return "The request was cancelled."
        }
    }

    var recoverySuggestion: String? {
        switch self {
        case .offline:
            return "Check your connection and try again."
        case .timedOut, .transport:
            return "Try again in a moment."
        case .http(let status, _, _) where status == 429:
            return "Wait a moment and try again."
        case .http(let status, _, _) where status >= 500:
            return "The service may be temporarily unavailable."
        case .decoding:
            return "This is usually temporary; try again."
        default:
            return nil
        }
    }

    var isRetryable: Bool {
        switch self {
        case .offline, .timedOut, .transport, .decoding:
            return true
        case let .http(status, _, _):
            return status >= 500 || status == 408 || status == 429
        case .invalidURL, .cancelled:
            return false
        }
    }

    /// Maps URLSession and decoding failures onto the cases above.
    static func map(_ error: Error, response: HTTPURLResponse? = nil, body: Data? = nil) -> APIError {
        if let apiError = error as? APIError { return apiError }
        if error is CancellationError { return .cancelled }

        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff:
                return .offline
            case .timedOut:
                return .timedOut
            case .cancelled:
                return .cancelled
            case .cannotFindHost, .cannotConnectToHost, .networkConnectionLost,
                 .dnsLookupFailed, .secureConnectionFailed, .serverCertificateUntrusted,
                 .serverCertificateHasBadDate, .serverCertificateNotYetValid,
                 .appTransportSecurityRequiresSecureConnection:
                return .transport("Could not connect to Ani.pm.")
            default:
                return .transport(urlError.localizedDescription)
            }
        }

        if let decodingError = error as? DecodingError {
            return .decoding(String(describing: decodingError))
        }

        if let response, !(200..<300).contains(response.statusCode) {
            let payload = body.flatMap { try? JSONDecoder().decode(APIErrorPayload.self, from: $0) }
            return .http(status: response.statusCode,
                         code: payload?.error.code,
                         message: payload?.error.message)
        }

        return .transport(error.localizedDescription)
    }
}
