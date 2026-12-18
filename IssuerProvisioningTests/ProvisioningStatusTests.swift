import PassKit
import Testing
@testable import IssuerProvisioning

struct Scenario: Sendable, CustomTestStringConvertible {
    let name: String
    let lastDigits: [String]
    var passes: [SecureElementPassSnapshot] = []
    /// The accounts for which `canAddSecureElementPass` answers true.
    var addable: Set<String> = []
    var isAvailable = true

    let onDevice: Bool
    let onWatch: Bool
    /// The accounts the framework must ask about, in order.
    var checked: [String] = []
    var reads = 1

    var testDescription: String { name }
}

struct ProvisioningStatusTests {
    @Test("Main rules", arguments: [
        Scenario(name: "No card in Wallet", lastDigits: ["1111"], onDevice: true, onWatch: false),
        Scenario(name: "Present, can be added to the Watch",
                 lastDigits: ["1111"], passes: [.cardA], addable: ["A"],
                 onDevice: false, onWatch: true, checked: ["A"]),
        Scenario(name: "Present, cannot be added to the Watch",
                 lastDigits: ["1111"], passes: [.cardA],
                 onDevice: false, onWatch: false, checked: ["A"]),
        Scenario(name: "One absent, one present and addable to the Watch",
                 lastDigits: ["1111", "2222"], passes: [.cardA], addable: ["A"],
                 onDevice: true, onWatch: true, checked: ["A"]),
        Scenario(name: "One absent, one present and not addable to the Watch",
                 lastDigits: ["1111", "2222"], passes: [.cardA],
                 onDevice: true, onWatch: false, checked: ["A"]),
        Scenario(name: "Only the second present card can be added to the Watch",
                 lastDigits: ["1111", "2222"], passes: [.cardA, .cardB], addable: ["B"],
                 onDevice: false, onWatch: true, checked: ["A", "B"]),
        Scenario(name: "Only unrelated passes in Wallet",
                 lastDigits: ["1111"], passes: [.cardB], addable: ["B"],
                 onDevice: true, onWatch: false),
    ])
    func mainRules(_ scenario: Scenario) {
        verify(scenario)
    }

    @Test("Special passes", arguments: [
        Scenario(name: "Deactivated pass",
                 lastDigits: ["1111"], passes: [.pass("1111", id: "A", deactivated: true)], addable: ["A"],
                 onDevice: true, onWatch: false),
        Scenario(name: "Same digits, one deactivated and one active",
                 lastDigits: ["1111"],
                 passes: [.pass("1111", id: "A", deactivated: true), .pass("1111", id: "A2")],
                 addable: ["A", "A2"],
                 onDevice: false, onWatch: true, checked: ["A2"]),
        Scenario(name: "Same digits, two active passes",
                 lastDigits: ["1111"], passes: [.cardA, .pass("1111", id: "A2")],
                 onDevice: false, onWatch: false, checked: ["A", "A2"]),
        Scenario(name: "Two passes for the same account",
                 lastDigits: ["1111"], passes: [.cardA, .cardA],
                 onDevice: false, onWatch: false, checked: ["A"]),
        Scenario(name: "Empty account identifier",
                 lastDigits: ["1111"], passes: [.pass("1111", id: "")], addable: [""],
                 onDevice: false, onWatch: false),
    ])
    func specialPasses(_ scenario: Scenario) {
        verify(scenario)
    }

    @Test("Input and library availability", arguments: [
        Scenario(name: "Empty list",
                 lastDigits: [], passes: [.cardA], addable: ["A"],
                 onDevice: false, onWatch: false, reads: 0),
        Scenario(name: "Only invalid entries",
                 lastDigits: ["", " ", "12a4", "١٢٣٤"], passes: [.cardA], addable: ["A"],
                 onDevice: false, onWatch: false, reads: 0),
        Scenario(name: "An invalid entry does not hide a valid one",
                 lastDigits: ["", "1111"], passes: [.cardA],
                 onDevice: false, onWatch: false, checked: ["A"]),
        Scenario(name: "A full card number is not a card missing from Wallet",
                 lastDigits: ["4000000000001111"], passes: [.cardA], addable: ["A"],
                 onDevice: false, onWatch: false, reads: 0),
        Scenario(name: "Duplicates",
                 lastDigits: ["1111", "1111"], passes: [.cardA],
                 onDevice: false, onWatch: false, checked: ["A"]),
        Scenario(name: "Surrounding spaces",
                 lastDigits: [" 1111\n"], passes: [.cardA],
                 onDevice: false, onWatch: false, checked: ["A"]),
        Scenario(name: "The leading zero matters",
                 lastDigits: ["0123"], passes: [.pass("123", id: "B"), .pass("0123", id: "A")], addable: ["B"],
                 onDevice: false, onWatch: false, checked: ["A"]),
        Scenario(name: "No partial match",
                 lastDigits: ["51111"], passes: [.cardA], addable: ["A"],
                 onDevice: true, onWatch: false),
        Scenario(name: "Pass library unavailable",
                 lastDigits: ["1111"], passes: [.cardA], addable: ["A"], isAvailable: false,
                 onDevice: false, onWatch: false, reads: 0),
    ])
    func inputAndAvailability(_ scenario: Scenario) {
        verify(scenario)
    }

    /// Runs the scenario with both authentication values, which must never change the result.
    private func verify(_ scenario: Scenario) {
        for requiresAuthentication in [true, false] {
            let library = FakePassLibrary(
                passes: scenario.passes,
                addableIdentifiers: scenario.addable,
                isAvailable: scenario.isAvailable
            )
            let status = library.makeProvider().status(
                forLastDigits: scenario.lastDigits,
                requiresAuthentication: requiresAuthentication
            )

            #expect(status.passEntriesAvailable == scenario.onDevice)
            #expect(status.remotePassEntriesAvailable == scenario.onWatch)
            #expect(status.requiresAuthentication == requiresAuthentication)
            #expect(library.checkedIdentifiers == scenario.checked)
            #expect(library.readCount == scenario.reads)
        }
    }
}
