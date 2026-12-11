import Foundation
@testable import IssuerProvisioning

/// An in-memory pass library that records how it is used.
final class FakePassLibrary: PassLibraryReading {
    let isAvailable: Bool
    private let passes: [SecureElementPassSnapshot]
    private let addableIdentifiers: Set<String>
    private let readDelay: TimeInterval

    private(set) var readCount = 0
    private(set) var checkedIdentifiers: [String] = []

    init(
        passes: [SecureElementPassSnapshot] = [],
        addableIdentifiers: Set<String> = [],
        isAvailable: Bool = true,
        readDelay: TimeInterval = 0
    ) {
        self.passes = passes
        self.addableIdentifiers = addableIdentifiers
        self.isAvailable = isAvailable
        self.readDelay = readDelay
    }

    func secureElementPasses() -> [SecureElementPassSnapshot] {
        readCount += 1
        if readDelay > 0 { Thread.sleep(forTimeInterval: readDelay) }
        return passes
    }

    func canAddPass(primaryAccountIdentifier: String) -> Bool {
        checkedIdentifiers.append(primaryAccountIdentifier)
        return addableIdentifiers.contains(primaryAccountIdentifier)
    }
}

extension SecureElementPassSnapshot {
    static func pass(_ suffix: String, id: String, deactivated: Bool = false) -> Self {
        Self(primaryAccountNumberSuffix: suffix, primaryAccountIdentifier: id, isDeactivated: deactivated)
    }

    static let cardA = pass("1111", id: "A")
    static let cardB = pass("2222", id: "B")
    static let cardC = pass("3333", id: "C")
}
