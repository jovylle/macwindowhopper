// WindowSearch.swift
// Type-to-filter for the switcher: which rows match a query, and in what order. Pure logic. The controller
// passes each row's window title and app name in list (recency) order and gets back indexes into that list.
//
// Gotchas:
// - Case and diacritics are ignored on both sides ("cafe" matches "Café"), so the query and the text fold the
//   same way.
// - The query is split on whitespace. Every word must appear in the title or in the app name. Different words
//   may match different fields.
// - Ranking, best first: (0) the first word starts the title or the app name; (1) the first word starts a word
//   inside the title or the app name; (2) any other match. Ties keep the input order, which is the recency order.
// - An empty query (or only spaces) matches every item, in input order.
// - Word boundary means the character before the match is not a letter or digit. A match at the very start counts.
// - No AppKit. Only Foundation string folding is used.

import Foundation

/// The text of one row that a query is matched against.
public struct SearchItem: Equatable, Sendable {
    public let title: String
    public let appName: String

    public init(title: String, appName: String) {
        self.title = title
        self.appName = appName
    }
}

public enum WindowSearch {
    /// The indexes of the items that match `query`, best match first. Matching items keep their input order
    /// within the same rank.
    public static func rank(query: String, items: [SearchItem]) -> [Int] {
        let words = fold(query).split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard let first = words.first else {
            return Array(items.indices)
        }
        var matches: [(index: Int, tier: Int)] = []
        for (index, item) in items.enumerated() {
            let title = fold(item.title)
            let app = fold(item.appName)
            let matchesAll = words.allSatisfy { word in title.contains(word) || app.contains(word) }
            guard matchesAll else { continue }
            matches.append((index, tier(of: first, title: title, app: app)))
        }
        matches.sort { lhs, rhs in
            lhs.tier != rhs.tier ? lhs.tier < rhs.tier : lhs.index < rhs.index
        }
        return matches.map(\.index)
    }

    /// True when a typed character belongs in the search query: a letter, a digit, or a space.
    public static func isTypeable(_ character: Character) -> Bool {
        character == " " || character.isLetter || character.isNumber
    }

    /// 0 when the first word starts the title or the app name, 1 when it starts a word inside either, else 2.
    private static func tier(of first: String, title: String, app: String) -> Int {
        if title.hasPrefix(first) || app.hasPrefix(first) {
            return 0
        }
        if startsWord(first, in: title) || startsWord(first, in: app) {
            return 1
        }
        return 2
    }

    /// True when `word` occurs in `text` at a position where the character before it is not a letter or digit.
    private static func startsWord(_ word: String, in text: String) -> Bool {
        var start = text.startIndex
        while start < text.endIndex, let found = text.range(of: word, range: start..<text.endIndex) {
            if found.lowerBound == text.startIndex || !isWordCharacter(text[text.index(before: found.lowerBound)]) {
                return true
            }
            start = text.index(after: found.lowerBound)
        }
        return false
    }

    private static func isWordCharacter(_ character: Character) -> Bool {
        character.isLetter || character.isNumber
    }

    /// Lower case with diacritics removed, so that matching ignores both.
    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}
