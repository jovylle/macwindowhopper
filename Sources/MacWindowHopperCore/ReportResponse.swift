// ReportResponse.swift
// What a send came to, in the words the user sees. The app runs the request and passes the HTTP status and body here.
// The status codes and messages are the ones "Report a problem" promises (see README, "Report a problem").
//
// Gotchas:
// - 201 returns {"id": ...}. 400, 401, 415 and 429 return {"error": ...}. The 400 text is the server's own message, and
//   it is cut to 200 characters. A 400 with no readable error says so instead of showing an empty line.
// - Transport failures (offline, timeout, no route) never reach this file: they have no status code. The app maps them
//   to unreachableMessage (ReportSender.swift).
// - Every failure keeps the user's text. The window decides that; these messages only describe what happened.
// - A 401 is reported as "This build is not allowed to send reports". The key or the source is wrong, and the user
//   cannot fix that. Copy report and Open a GitHub issue still work.

import Foundation

public enum ReportSendResult: Equatable, Sendable {
    case sent(ticketID: String)
    case failed(message: String)
}

public enum ReportResponse {
    public static let unreachableMessage = "Could not reach the support service"
    public static let notAllowedMessage = "This build is not allowed to send reports"
    public static let rateLimitedMessage = "Too many reports. Please try again later."
    public static let genericMessage = "The report could not be sent. Try again later."
    public static let serverTextLimit = 200
    private static let noReasonText = "the server gave no reason"

    /// The result for an HTTP response. `body` is the response body.
    public static func interpret(statusCode: Int, body: Data) -> ReportSendResult {
        switch statusCode {
        case 201:
            return .sent(ticketID: ticketID(in: body) ?? "unknown")
        case 400:
            return .failed(message: "The report was not accepted: " + serverError(in: body))
        case 401:
            return .failed(message: notAllowedMessage)
        case 429:
            return .failed(message: rateLimitedMessage)
        default:
            return .failed(message: genericMessage)
        }
    }

    private struct Reply: Decodable {
        let id: String?
    }

    private struct Problem: Decodable {
        let error: String?
    }

    private static func ticketID(in body: Data) -> String? {
        guard let reply = try? JSONDecoder().decode(Reply.self, from: body), let id = reply.id, !id.isEmpty else {
            return nil
        }
        return id
    }

    /// The server's error text, trimmed and cut to `serverTextLimit` characters.
    private static func serverError(in body: Data) -> String {
        let text = (try? JSONDecoder().decode(Problem.self, from: body))?.error ?? ""
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return noReasonText }
        return String(trimmed.prefix(serverTextLimit))
    }
}
