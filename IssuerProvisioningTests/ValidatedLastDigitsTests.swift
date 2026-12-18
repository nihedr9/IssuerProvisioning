import Testing
@testable import IssuerProvisioning

struct ValidatedLastDigitsTests {
    typealias Problem = ValidatedLastDigits.Problem

    @Test("Accepted without a problem", arguments: [
        "1234", "0123", "51234", " 1234\n",
        "12345678901", // 11 digits, the longest accepted
    ])
    func accepted(_ entry: String) {
        let input = ValidatedLastDigits([entry])

        #expect(input.suffixes.count == 1)
        #expect(input.problems.isEmpty)
    }

    @Test("Ignored, with a problem", arguments: [
        "", " ", "12a4", "•••• 1234", "-123", "١٢٣٤", "１２３４", "1️⃣234",
        "411111111111", // 12 digits, the shortest refused
        "4111111111111111", "4111 1111 1111 1111",
    ])
    func ignored(_ entry: String) {
        let input = ValidatedLastDigits([entry])

        #expect(input.suffixes.isEmpty)
        #expect(input.problems.count == 1)
    }

    @Test("A short entry is used, with a problem about the leading zero")
    func shortEntry() {
        let input = ValidatedLastDigits(["123"])

        #expect(input.suffixes == ["123"])
        #expect(input.problems == [Problem(kind: .short, count: 1)])
    }

    @Test("Problems count the entries of each kind")
    func problems() {
        let input = ValidatedLastDigits(["5678", "987", "98x7", "", "9876987698769876"])

        #expect(input.suffixes == ["5678", "987"])
        #expect(input.problems == [
            Problem(kind: .notDigits, count: 2),
            Problem(kind: .fullCardNumber, count: 1),
            Problem(kind: .short, count: 1),
        ])
    }
}
