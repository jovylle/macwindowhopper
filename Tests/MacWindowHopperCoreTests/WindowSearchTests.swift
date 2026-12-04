// WindowSearchTests.swift
// Type-to-filter matching: empty query, every word must match, ranking tiers, case and diacritic folding,
// stable ties, and which typed characters count.
//
// Gotchas:
// - The ranking expectations list indexes in input order, so a change to the tie rule shows up here first.

import Testing
@testable import MacWindowHopperCore

@Suite("Window search")
struct WindowSearchTests {
    private func item(_ title: String, _ app: String) -> SearchItem {
        SearchItem(title: title, appName: app)
    }

    @Test func emptyQueryReturnsEveryIndexInOrder() {
        let items = [item("A", "Notes"), item("B", "Safari"), item("C", "Mail")]
        #expect(WindowSearch.rank(query: "", items: items) == [0, 1, 2])
        #expect(WindowSearch.rank(query: "   ", items: items) == [0, 1, 2])
    }

    @Test func everyWordMustMatchTitleOrAppName() {
        let items = [
            item("Hop Hints design review", "Safari"),
            item("Weekly planning notes", "Notes"),
            item("Notes for hop", "Terminal"),
        ]
        #expect(WindowSearch.rank(query: "hop notes", items: items) == [2])
    }

    @Test func differentWordsMayMatchDifferentFields() {
        let items = [item("Hop Hints design review", "Safari")]
        #expect(WindowSearch.rank(query: "safari hint", items: items) == [0])
    }

    @Test func rankingPutsPrefixMatchesFirstThenWordStartsThenSubstrings() {
        let items = [
            item("Mail archive", "Mail"),      // 0: title starts with the word
            item("archive mail", "Notes"),     // 1: word start inside the title
            item("Something mail", "X"),       // 2: word start inside the title
            item("Zzz", "Mailer"),             // 3: app name starts with the word
            item("Gmail thing", "Chrome"),     // 4: plain substring only
        ]
        #expect(WindowSearch.rank(query: "mail", items: items) == [0, 3, 1, 2, 4])
    }

    @Test func matchingIgnoresCase() {
        let items = [item("Hop Hints", "Safari")]
        #expect(WindowSearch.rank(query: "HOP", items: items) == [0])
        #expect(WindowSearch.rank(query: "safari", items: items) == [0])
    }

    @Test func noMatchReturnsEmpty() {
        let items = [item("Hop Hints", "Safari"), item("Notes", "Notes")]
        #expect(WindowSearch.rank(query: "zebra", items: items).isEmpty)
        #expect(WindowSearch.rank(query: "hop zebra", items: items).isEmpty)
        #expect(WindowSearch.rank(query: "zebra", items: []).isEmpty)
    }

    @Test func tiesKeepTheRecencyOrder() {
        let items = [item("b term", "Notes"), item("a term", "Notes"), item("c term", "Notes")]
        #expect(WindowSearch.rank(query: "term", items: items) == [0, 1, 2])
    }

    @Test func diacriticsAreIgnoredOnBothSides() {
        #expect(WindowSearch.rank(query: "cafe", items: [item("Café notes", "Safari")]) == [0])
        #expect(WindowSearch.rank(query: "café", items: [item("Cafe menu", "Safari")]) == [0])
    }

    @Test func typeableCharactersAreLettersDigitsAndSpace() {
        #expect(WindowSearch.isTypeable("a"))
        #expect(WindowSearch.isTypeable("Z"))
        #expect(WindowSearch.isTypeable("7"))
        #expect(WindowSearch.isTypeable(" "))
        #expect(WindowSearch.isTypeable("é"))
        #expect(!WindowSearch.isTypeable("/"))
        #expect(!WindowSearch.isTypeable("-"))
    }
}
