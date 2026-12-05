// ReportRequest.swift
// Builds the POST for a "Report a problem" send and decides which endpoints may be used. It builds a URLRequest value
// only: nothing is sent here. The app sends it (ReportSender.swift).
//
// Gotchas:
// - Only https is allowed. Plain http is allowed for localhost and 127.0.0.1 only, so a local supportdesk can be tried.
//   Any other scheme or host is refused, and no request is built.
// - The key goes in the x-supportdesk-key header and nowhere else. It is never part of the body, the disclosure or the
//   copied text, so the key cannot show up in what the user reads.
// - The cache policy and the 10 s timeout are set on the request too, not only on the session, so a request built
//   here behaves the same however it is sent.

import Foundation

public enum ReportRequest {
    public static let timeout: TimeInterval = 10
    public static let keyHeader = "x-supportdesk-key"

    /// True when a report may be sent to `endpoint`: https, or http to localhost or 127.0.0.1.
    public static func isAllowed(_ endpoint: URL) -> Bool {
        guard let scheme = endpoint.scheme?.lowercased(), let host = endpoint.host?.lowercased() else { return false }
        if scheme == "https" {
            return true
        }
        return scheme == "http" && (host == "localhost" || host == "127.0.0.1")
    }

    /// The POST for `body`, or nil when the endpoint is not allowed or the key is empty.
    public static func make(endpoint: URL, key: String, body: Data) -> URLRequest? {
        guard isAllowed(endpoint), !key.isEmpty else { return nil }
        var request = URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(key, forHTTPHeaderField: keyHeader)
        request.httpBody = body
        return request
    }
}
