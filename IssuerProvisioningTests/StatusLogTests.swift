import Testing
@testable import IssuerProvisioning

struct StatusLogTests {
    typealias Level = ProvisioningStatusProvider.LogLevel

    @Test("Each level includes the previous ones", arguments: [
        (Level.off, []),
        (.error, ["1 of 3 entries ignored: only the digits 0 to 9 are accepted."]),
        (.info, [
            "1 of 3 entries ignored: only the digits 0 to 9 are accepted.",
            "Answered in 12 ms. Card to add on this device: true, on Apple Watch: false.",
        ]),
        (.debug, [
            "1 of 3 entries ignored: only the digits 0 to 9 are accepted.",
            "Cards to look for: 2. Passes this extension can see: 1, read in 5 ms.",
            "Watch check in 7 ms. Can be added: false.",
            "Answered in 12 ms. Card to add on this device: true, on Apple Watch: false.",
        ]),
    ])
    func levels(level: Level, expected: [String]) {
        let library = FakePassLibrary(passes: [.cardA], readTime: .milliseconds(5), checkTime: .milliseconds(7))

        #expect(messages(at: level, forLastDigits: ["1111", "2222", "12a4"], library: library) == expected)
    }

    @Test("Problems that change the answer are reported")
    func problems() {
        let slow = FakePassLibrary(passes: [.cardA], readTime: .milliseconds(60))
        let unavailable = FakePassLibrary(isAvailable: false)

        #expect(messages(at: .error, forLastDigits: ["1111"], library: slow)
            == ["Out of time: some cards were not checked for the Apple Watch."])
        #expect(messages(at: .error, forLastDigits: ["1111"], library: unavailable)
            == ["This device has no pass library, so there is nothing to add."])
    }

    @Test("An answer later than Wallet's limit is an error, at every level except off", arguments: [
        Level.error, .info, .debug,
    ])
    func lateAnswer(level: Level) {
        let library = FakePassLibrary(passes: [.cardA], readTime: .milliseconds(120))

        let messages = messages(at: level, forLastDigits: ["1111"], library: library)

        #expect(messages.last == "Answered 120 ms after the request, later than Wallet's limit of 100 ms.")
    }

    @Test("An answer just within Wallet's limit is not reported as late")
    func answerWithinLimit() {
        let library = FakePassLibrary(passes: [.cardA], readTime: .milliseconds(99))

        #expect(messages(at: .error, forLastDigits: ["1111"], library: library)
            == ["Out of time: some cards were not checked for the Apple Watch."])
    }

    @Test("Problems with the input count the entries and never contain one")
    func inputProblems() {
        let library = FakePassLibrary()

        let messages = messages(at: .error, forLastDigits: ["5678", "987", "98x7", "", "9876987698769876"], library: library)

        #expect(messages == [
            "2 of 5 entries ignored: only the digits 0 to 9 are accepted.",
            "1 of 5 entries ignored: as long as a full card number. Pass only the last digits.",
            "1 of 5 entries have fewer than 4 digits: check that a leading zero was not lost.",
        ])
    }

    @Test("No message contains digits or an identifier")
    func privacy() {
        let library = FakePassLibrary(passes: [.pass("98765", id: "secret-account")])
        let lastDigits = ["98765", "87654", "9876543210987654", "76x54", "987"]

        let messages = messages(at: .debug, forLastDigits: lastDigits, library: library)

        #expect(messages.count == 6)
        for secret in lastDigits + ["secret-account"] {
            #expect(!messages.contains { $0.contains(secret) })
        }
    }

    private func messages(at level: Level, forLastDigits lastDigits: [String], library: FakePassLibrary) -> [String] {
        let recorder = EventRecorder()
        let log = StatusLog(level: level, write: recorder.append)
        _ = library.makeProvider(log: log).status(forLastDigits: lastDigits, requiresAuthentication: false)
        return recorder.messages
    }
}
