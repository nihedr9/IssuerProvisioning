import Testing
@testable import IssuerProvisioning

struct ValidatedLastDigitsTests {
    @Test("Accepted without a warning", arguments: ["1234", "0123", "51234", " 1234\n"])
    func accepted(_ entry: String) {
        let input = ValidatedLastDigits([entry])

        #expect(input.suffixes.count == 1)
        #expect(input.warnings.isEmpty)
    }

    @Test("Ignored with a warning", arguments: [
        "", " ", "12a4", "•••• 1234", "-123", "١٢٣٤", "１２３４", "1️⃣234",
        "411111111111", "4111111111111111", "4111 1111 1111 1111",
    ])
    func ignored(_ entry: String) {
        let input = ValidatedLastDigits([entry])

        #expect(input.suffixes.isEmpty)
        #expect(input.warnings.count == 1)
    }

    @Test("A short entry is used, with a warning about the leading zero")
    func shortEntry() {
        let input = ValidatedLastDigits(["123"])

        #expect(input.suffixes == ["123"])
        #expect(input.warnings.count == 1)
    }

    @Test("Warnings count the problems and never contain an entry")
    func warnings() {
        let input = ValidatedLastDigits(["5678", "987", "98x7", "", "9876987698769876"])

        #expect(input.suffixes == ["5678", "987"])
        #expect(input.warnings == [
            "2 of 5 entries ignored: only the digits 0 to 9 are accepted.",
            "1 of 5 entries ignored: as long as a full card number. Pass only the last digits.",
            "1 of 5 entries have fewer than 4 digits: check that a leading zero was not lost.",
        ])
    }
}
