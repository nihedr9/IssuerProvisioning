internal import Foundation

/// The last digits that can be used, and what was wrong with the others.
///
/// The warnings say how many entries are wrong and why. They never contain an entry, because the
/// provider writes them to the device log.
struct ValidatedLastDigits: Equatable, Sendable {
    /// A full card number never matches a pass, so the card would always look missing from Wallet.
    private static let shortestCardNumber = 12

    /// Apple says a suffix generally has four or five digits. Shorter entries are still used,
    /// because Apple does not give a minimum.
    private static let usualSuffixLength = 4

    let suffixes: Set<String>
    let warnings: [String]

    init(_ entries: [String]) {
        var suffixes: Set<String> = []
        var invalid = 0, tooLong = 0, short = 0

        for entry in entries {
            let digits = entry.trimmingCharacters(in: .whitespacesAndNewlines)
            if !Self.containsOnlyDigits(digits) {
                invalid += 1
            } else if digits.count >= Self.shortestCardNumber {
                tooLong += 1
            } else {
                if digits.count < Self.usualSuffixLength { short += 1 }
                suffixes.insert(digits)
            }
        }

        self.suffixes = suffixes
        warnings = [
            (invalid, "entries ignored: only the digits 0 to 9 are accepted."),
            (tooLong, "entries ignored: as long as a full card number. Pass only the last digits."),
            (short, "entries have fewer than \(Self.usualSuffixLength) digits: check that a leading zero was not lost."),
        ]
        .filter { count, _ in count > 0 }
        .map { count, problem in "\(count) of \(entries.count) \(problem)" }
    }

    /// Compares bytes, because some characters that are not digits sort between "0" and "9".
    private static func containsOnlyDigits(_ text: String) -> Bool {
        let digits = UInt8(ascii: "0")...UInt8(ascii: "9")
        return !text.isEmpty && text.utf8.allSatisfy(digits.contains)
    }
}
