internal import os

extension ProvisioningStatusProvider {
    /// How much the framework writes to the device log.
    ///
    /// Each level includes the previous ones. At every level, the messages contain counts, results and
    /// durations, never digits or identifiers.
    public enum LogLevel: Comparable, Sendable {
        /// Nothing.
        case off
        /// Problems, such as an ignored entry or a lack of time.
        case error
        /// The answer to each call, and the time it took.
        case info
        /// Each step: the number of passes the extension can see, and the result of each Watch check.
        case debug
    }
}

/// Writes the messages that the caller asked for.
struct StatusLog {
    typealias Level = ProvisioningStatusProvider.LogLevel

    private static let logger = Logger(subsystem: "com.nihedmajdoub.IssuerProvisioning", category: "Status")

    private let level: Level
    private let write: (Level, String) -> Void

    init(level: Level, write: @escaping (Level, String) -> Void = Self.writeToDeviceLog) {
        self.level = level
        self.write = write
    }

    func error(_ message: @autoclosure () -> String) { log(.error, message) }
    func info(_ message: @autoclosure () -> String) { log(.info, message) }
    func debug(_ message: @autoclosure () -> String) { log(.debug, message) }

    /// The text is only built when it is written, because Wallet is waiting for the answer.
    private func log(_ messageLevel: Level, _ message: () -> String) {
        guard messageLevel <= level else { return }
        write(messageLevel, message())
    }

    private static func writeToDeviceLog(_ level: Level, _ message: String) {
        let type: OSLogType = switch level {
        case .off, .debug: .debug
        case .info: .info
        case .error: .error
        }
        logger.log(level: type, "\(message, privacy: .public)")
    }
}
