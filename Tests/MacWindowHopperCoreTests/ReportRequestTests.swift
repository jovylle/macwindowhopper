// ReportRequestTests.swift
// The send rules that are pure: which endpoints may be used, the request's method, headers, timeout and body, and what
// each HTTP status means to the user (201, 400, 401, 429 and anything else).
//
// Gotchas:
// - Only URLRequest values are built here. No session is made and nothing is sent, so these tests cannot reach the
//   network. Endpoints and keys are examples (example.com and a made-up key).
// - The response texts are compared exactly. They are what the user reads, so a changed word is a changed promise.

import Foundation
import Testing
@testable import MacWindowHopperCore

@Suite("Report endpoint rule")
struct ReportEndpointTests {
    @Test func httpsIsAllowed() throws {
        #expect(ReportRequest.isAllowed(try #require(URL(string: "https://support.example.com/api/intake"))))
    }

    @Test func plainHttpIsAllowedOnlyForLoopbackHosts() throws {
        #expect(ReportRequest.isAllowed(try #require(URL(string: "http://localhost:8080/api/intake"))))
        #expect(ReportRequest.isAllowed(try #require(URL(string: "http://127.0.0.1:3000/api/intake"))))
        #expect(!ReportRequest.isAllowed(try #require(URL(string: "http://support.example.com/api/intake"))))
        #expect(!ReportRequest.isAllowed(try #require(URL(string: "http://10.0.0.5/api/intake"))))
    }

    @Test func otherSchemesAreRefused() throws {
        #expect(!ReportRequest.isAllowed(try #require(URL(string: "ftp://support.example.com/api/intake"))))
        #expect(!ReportRequest.isAllowed(try #require(URL(string: "file:///tmp/intake"))))
    }
}

@Suite("Report request")
struct ReportRequestTests {
    private let endpoint = URL(string: "https://support.example.com/api/intake")
    private let fakeKey = "example-key-123"
    private let body = Data(#"{"subject":"abc"}"#.utf8)

    @Test func requestIsAPostWithTheBodyJSONAndTheKeyHeader() throws {
        let endpoint = try #require(self.endpoint)
        let request = try #require(ReportRequest.make(endpoint: endpoint, key: fakeKey, body: body))
        #expect(request.url == endpoint)
        #expect(request.httpMethod == "POST")
        #expect(request.httpBody == body)
        #expect(request.value(forHTTPHeaderField: "content-type") == "application/json")
        #expect(request.value(forHTTPHeaderField: "x-supportdesk-key") == fakeKey)
    }

    @Test func requestHasTenSecondTimeoutAndNoCache() throws {
        let endpoint = try #require(self.endpoint)
        let request = try #require(ReportRequest.make(endpoint: endpoint, key: fakeKey, body: body))
        #expect(request.timeoutInterval == 10)
        #expect(request.cachePolicy == .reloadIgnoringLocalCacheData)
    }

    @Test func keyIsOnlyInTheHeaderNotInTheBody() throws {
        let endpoint = try #require(self.endpoint)
        let request = try #require(ReportRequest.make(endpoint: endpoint, key: fakeKey, body: body))
        let bodyText = String(decoding: request.httpBody ?? Data(), as: UTF8.self)
        #expect(!bodyText.contains(fakeKey))
    }

    @Test func noRequestIsBuiltForAnUnsafeEndpointOrAnEmptyKey() throws {
        let plain = try #require(URL(string: "http://support.example.com/api/intake"))
        #expect(ReportRequest.make(endpoint: plain, key: fakeKey, body: body) == nil)
        let endpoint = try #require(self.endpoint)
        #expect(ReportRequest.make(endpoint: endpoint, key: "", body: body) == nil)
    }
}

@Suite("Report response")
struct ReportResponseTests {
    private func reply(_ json: String) -> Data {
        Data(json.utf8)
    }

    @Test func createdIsSentWithTheTicketID() {
        let result = ReportResponse.interpret(statusCode: 201, body: reply(#"{"id":"t-42","message":"Thank you."}"#))
        #expect(result == .sent(ticketID: "t-42"))
    }

    @Test func createdWithoutAnIDStillReportsSent() {
        let result = ReportResponse.interpret(statusCode: 201, body: reply("{}"))
        #expect(result == .sent(ticketID: "unknown"))
    }

    @Test func badRequestShowsTheServerTextAfterAPrefix() {
        let result = ReportResponse.interpret(
            statusCode: 400,
            body: reply(#"{"error":"body: String must contain at least 10 character(s)"}"#)
        )
        #expect(result == .failed(message: "The report was not accepted: body: String must contain at least 10 character(s)"))
    }

    @Test func badRequestServerTextIsCutTo200Characters() {
        let long = String(repeating: "e", count: 500)
        let result = ReportResponse.interpret(statusCode: 400, body: reply(#"{"error":"\#(long)"}"#))
        guard case .failed(let message) = result else {
            Issue.record("expected a failure")
            return
        }
        #expect(message == "The report was not accepted: " + String(repeating: "e", count: 200))
    }

    @Test func badRequestWithNoReadableErrorSaysSo() {
        let result = ReportResponse.interpret(statusCode: 400, body: Data("<html>".utf8))
        #expect(result == .failed(message: "The report was not accepted: the server gave no reason"))
    }

    @Test func unauthorizedSaysThisBuildIsNotAllowed() {
        let result = ReportResponse.interpret(statusCode: 401, body: reply(#"{"error":"Unknown key or origin."}"#))
        #expect(result == .failed(message: "This build is not allowed to send reports"))
    }

    @Test func tooManyRequestsAsksForLaterRetry() {
        let result = ReportResponse.interpret(statusCode: 429, body: reply(#"{"error":"Too many reports."}"#))
        #expect(result == .failed(message: "Too many reports. Please try again later."))
    }

    @Test func anyOtherStatusGivesTheGenericMessage() {
        for status in [200, 404, 415, 500, 503] {
            let result = ReportResponse.interpret(statusCode: status, body: Data())
            #expect(result == .failed(message: "The report could not be sent. Try again later."))
        }
    }

    @Test func unreachableMessageIsTheOneThePromiseNames() {
        #expect(ReportResponse.unreachableMessage == "Could not reach the support service")
    }
}
