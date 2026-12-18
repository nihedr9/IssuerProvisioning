internal import os

extension ProvisioningStatusProvider {
    /// How much the framework writes to the device log.
    ///
    /// Each level includes the previous ones. At every level, the messages contain counts, results and
    /// durations, never digits or identifiers. Every level except ``off`` also marks the steps of each
    /// request for Instruments.
    public enum LogLevel: Comparable, Sendable {
        /// Nothing.
        case off
        /// Problems, such as an ignored entry, a lack of time or a late answer.
        case error
        /// The answer to each call, and the time it took.
        case info
        /// Each step: the number of passes the extension can see, and the result of each Watch check.
        case debug
    }
}

/// Something the framework reports.
///
/// Its values are counts, durations and results. None of them can hold text, so card data cannot
/// reach the device log.
enum StatusEvent: Equatable, Sendable {
    case inputProblem(ValidatedLastDigits.Problem, total: Int)
    case noUsableEntry
    case noPassLibrary
    case passesRead(cards: Int, visiblePasses: Int, milliseconds: UInt64)
    case outOfTime
    case watchCheck(milliseconds: UInt64, canAdd: Bool)
    case answered(milliseconds: UInt64, onDevice: Bool, onWatch: Bool)
    case late(milliseconds: UInt64)

    var level: ProvisioningStatusProvider.LogLevel {
        switch self {
        case .inputProblem, .noPassLibrary, .outOfTime, .late: .error
        case .answered: .info
        case .noUsableEntry, .passesRead, .watchCheck: .debug
        }
    }

    var message: String {
        switch self {
        case let .inputProblem(problem, total):
            switch problem.kind {
            case .notDigits:
                "\(problem.count) of \(total) entries ignored: only the digits 0 to 9 are accepted."
            case .fullCardNumber:
                "\(problem.count) of \(total) entries ignored: as long as a full card number. Pass only the last digits."
            case .short:
                "\(problem.count) of \(total) entries have fewer than \(ValidatedLastDigits.usualSuffixLength) digits: check that a leading zero was not lost."
            }
        case .noUsableEntry:
            "No usable entry, so there is nothing to add."
        case .noPassLibrary:
            "This device has no pass library, so there is nothing to add."
        case let .passesRead(cards, visiblePasses, milliseconds):
            "Cards to look for: \(cards). Passes this extension can see: \(visiblePasses), read in \(milliseconds) ms."
        case .outOfTime:
            "Out of time: some cards were not checked for the Apple Watch."
        case let .watchCheck(milliseconds, canAdd):
            "Watch check in \(milliseconds) ms. Can be added: \(canAdd)."
        case let .answered(milliseconds, onDevice, onWatch):
            "Answered in \(milliseconds) ms. Card to add on this device: \(onDevice), on Apple Watch: \(onWatch)."
        case let .late(milliseconds):
            "Answered \(milliseconds) ms after the request, later than Wallet's limit of 100 ms."
        }
    }
}

/// Writes the events that the customer asked for, and marks the steps of each request for Instruments.
struct StatusLog: Sendable {
    typealias Level = ProvisioningStatusProvider.LogLevel

    private static let subsystem = "com.nihedmajdoub.IssuerProvisioning"
    private static let logger = Logger(subsystem: subsystem, category: "Status")

    private let level: Level
    private let write: @Sendable (StatusEvent) -> Void
    private let signposter: OSSignposter

    init(level: Level, write: @escaping @Sendable (StatusEvent) -> Void = Self.writeToDeviceLog) {
        self.level = level
        self.write = write
        signposter = level == .off ? .disabled : OSSignposter(subsystem: Self.subsystem, category: .pointsOfInterest)
    }

    func record(_ event: StatusEvent) {
        guard event.level <= level else { return }
        write(event)
    }

    /// Shows the duration of `task` in the Points of Interest instrument.
    func interval<Result>(_ name: StaticString, _ task: () -> Result) -> Result {
        let state = signposter.beginInterval(name, id: signposter.makeSignpostID())
        defer { signposter.endInterval(name, state) }
        return task()
    }

    private static func writeToDeviceLog(_ event: StatusEvent) {
        let type: OSLogType = switch event.level {
        case .off, .debug: .debug
        case .info: .info
        case .error: .error
        }
        // The message only contains the values of the event, which are never card data.
        logger.log(level: type, "\(event.message, privacy: .public)")
    }
}
