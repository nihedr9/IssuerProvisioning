internal import Foundation

/// The last digits that can be used, and what was wrong with the others.
///
/// A problem only says how many entries it concerns, never which ones, because the provider writes
/// it to the device log.
struct ValidatedLastDigits: Equatable, Sendable {
    struct Problem: Equatable, Sendable {
        enum Kind: Sendable {
            /// Ignored: empty, or contains something other than the digits 0 to 9.
            case notDigits
            /// Ignored: as long as a full card number.
            case fullCardNumber
            /// Used, but shorter than usual. A leading zero may have been lost.
            case short
        }

        let kind: Kind
        let count: Int
    }

    /// A full card number never matches a pass, so the card would always look missing from Wallet.
    static let shortestCardNumber = 12

    /// Apple says a suffix generally has four or five digits. Shorter entries are still used,
    /// because Apple does not give a minimum.
    static let usualSuffixLength = 4

    let suffixes: Set<String>
    let problems: [Problem]

    init(_ entries: [String]) {
        var suffixes: Set<String> = []
        var notDigits = 0, fullCardNumbers = 0, short = 0

        for entry in entries {
            let digits = entry.trimmingCharacters(in: .whitespacesAndNewlines)
            if !Self.containsOnlyDigits(digits) {
                notDigits += 1
            } else if digits.count >= Self.shortestCardNumber {
                fullCardNumbers += 1
            } else {
                if digits.count < Self.usualSuffixLength { short += 1 }
                suffixes.insert(digits)
            }
        }

        self.suffixes = suffixes
        problems = [
            Problem(kind: .notDigits, count: notDigits),
            Problem(kind: .fullCardNumber, count: fullCardNumbers),
            Problem(kind: .short, count: short),
        ]
        .filter { $0.count > 0 }
    }

    /// Compares bytes, because some characters that are not digits sort between "0" and "9".
    private static func containsOnlyDigits(_ text: String) -> Bool {
        let digits = UInt8(ascii: "0")...UInt8(ascii: "9")
        return !text.isEmpty && text.utf8.allSatisfy(digits.contains)
    }
}
