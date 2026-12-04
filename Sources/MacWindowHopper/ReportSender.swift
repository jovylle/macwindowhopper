// ReportSender.swift
// Sends one "Report a problem" request with URLSession and returns what happened as a ReportSendResult. This is the only
// code in the app that opens a connection for a report, and it runs only after the user presses Send.
//
// Gotchas:
// - The session is ephemeral, with no cookie storage and no URL cache, so nothing from one report is kept for the next.
//   It is invalidated when the send finishes.
// - Offline, timeout and any other URLError become "Could not reach the support service". Any other error becomes the
//   generic message. Status codes are read by ReportResponse.interpret in Core.
// - Nothing here logs the request or the response. The key is only in the request header.

import Foundation
import MacWindowHopperCore

enum ReportSender {
    /// No cookies, no cache, no credentials stored, and a 10 s limit on the request and on the whole transfer.
    static func configuration() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.urlCredentialStorage = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = ReportRequest.timeout
        configuration.timeoutIntervalForResource = ReportRequest.timeout
        return configuration
    }

    /// Posts `request` and returns the outcome. Never throws.
    static func send(_ request: URLRequest) async -> ReportSendResult {
        let session = URLSession(configuration: configuration())
        defer { session.finishTasksAndInvalidate() }
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return .failed(message: ReportResponse.genericMessage)
            }
            return ReportResponse.interpret(statusCode: http.statusCode, body: data)
        } catch is URLError {
            return .failed(message: ReportResponse.unreachableMessage)
        } catch {
            return .failed(message: ReportResponse.genericMessage)
        }
    }
}
