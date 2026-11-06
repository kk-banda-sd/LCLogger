import UIKit

public protocol LCLoggerErrorProtocol {
    var errorMessage: String { get }
}

/// Logger that can be called from any thread or actor.
///
/// Every piece of mutable state lives in `LCLockIsolated`, so the compiler checks
/// the `Sendable` conformance itself and an instance can be stored in a global
/// `let` under Swift 6 strict concurrency.
public final class LCLogger: Sendable {

    /// Turns the logger off completely: nothing is printed and nothing is stored.
    public var enabled: Bool {
        get { state.withLock { $0.isEnabled } }
        set { state.withLock { $0.isEnabled = newValue } }
    }

    private let output: LogOutput
    private let state = LCLockIsolated(State())

    private init(prefix: String?, suffix: String?) {
        output = LogOutput(prefix: prefix, suffix: suffix)
    }

    public func construct(_ message: Any? = nil, type: String = "", filePath: String = #fileID, line: Int = #line) {
        guard let count = state.withLock({ $0.nextInitCount() }) else { return }
        emit(LCLoggerLog(message: message, type: type, filePath: filePath, line: line, kind: .construct(count)))
    }

    public func destruct(_ message: Any? = nil, type: String = "", filePath: String = #fileID, line: Int = #line) {
        guard let count = state.withLock({ $0.nextDeinitCount() }) else { return }
        emit(LCLoggerLog(message: message, type: type, filePath: filePath, line: line, kind: .destruct(count)))
    }

    public func log(_ message: Any, type: String = "", filePath: String = #fileID, line: Int = #line) {
        write(LCLoggerLog(message: message, type: type, filePath: filePath, line: line, kind: .debug))
    }

    public func warning(_ message: Any, type: String = "", filePath: String = #fileID, line: Int = #line) {
        write(LCLoggerLog(message: message, type: type, filePath: filePath, line: line, kind: .warning))
    }

    public func error(_ error: Error, type: String = "", filePath: String = #fileID, line: Int = #line) {
        let errorMessage: String
        if let error = error as? LCLoggerErrorProtocol {
            errorMessage = error.errorMessage
        } else if let error = error as? DecodingError {
            errorMessage = error.debugDescription
        } else {
            errorMessage = error.localizedDescription
        }
        self.error(errorMessage, type: type, filePath: filePath, line: line)
    }

    public func error(_ error: String, type: String = "", filePath: String = #fileID, line: Int = #line) {
        write(LCLoggerLog(message: error, type: type, filePath: filePath, line: line, kind: .error))
    }

    public func spacer(filePath: String = #fileID, line: Int = #line) {
        write(LCLoggerLog(message: "-=-=-=-=-=-=-=-=-=-=-=-=-=-=-", type: "", filePath: filePath, line: line, kind: .separator))
    }

    @available(iOS 14.0, *)
    @MainActor
    public func showDebug(on viewController: UIViewController?) {
        guard let viewController, viewController.presentedViewController == nil else { return }
        let navigationController = UINavigationController(rootViewController: LCLoggerViewController())
        navigationController.modalPresentationStyle = .fullScreen
        viewController.present(navigationController, animated: true)
    }
}

// MARK: - Shared
public extension LCLogger {
    /// Returns the instance for the given prefix/suffix pair, creating it once.
    ///
    /// Instances are cached so that the `INIT`/`DEINIT` counters keep counting
    /// across call sites instead of restarting on every call.
    static func shared(prefix: String? = nil, suffix: String? = nil) -> LCLogger {
        let key = "\(prefix ?? "")\u{1}\(suffix ?? "")"
        return instances.withLock { cache in
            if let instance = cache[key] { return instance }
            let instance = LCLogger(prefix: prefix, suffix: suffix)
            cache[key] = instance
            return instance
        }
    }
}

// MARK: - History
public extension LCLogger {
    /// Maximum number of logs kept in memory for the debug screen. Defaults to 2000.
    static var historyLimit: Int {
        get { LCLoggerStore.shared.limit }
        set { LCLoggerStore.shared.limit = newValue }
    }

    /// Drops every log collected so far.
    static func clearHistory() {
        LCLoggerStore.shared.clear()
    }
}

// MARK: - State
private extension LCLogger {
    static let instances = LCLockIsolated<[String: LCLogger]>([:])

    struct State: Sendable {
        var isEnabled = true
        var countOfInit = 0
        var countOfDeinit = 0

        /// Checks `isEnabled` and increments the counter in one critical section,
        /// so a concurrent `enabled = false` cannot count an object whose log is then dropped.
        mutating func nextInitCount() -> Int? {
            guard isEnabled else { return nil }
            countOfInit += 1
            return countOfInit
        }

        mutating func nextDeinitCount() -> Int? {
            guard isEnabled else { return nil }
            countOfDeinit += 1
            return countOfDeinit
        }
    }
}

// MARK: - Private Methods
private extension LCLogger {
    /// The log is built only when the logger is enabled: message conversion
    /// and file name parsing are skipped entirely for a disabled logger.
    func write(_ log: @autoclosure () -> LCLoggerLog) {
        guard enabled else { return }
        emit(log())
    }

    func emit(_ log: LCLoggerLog) {
        output.write(log.formattedMessage)
        LCLoggerStore.shared.append(log)
    }
}

// MARK: - LogOutput
private struct LogOutput: Sendable {
    let prefix: String?
    let suffix: String?

    func write(_ message: String) {
#if DEBUG
        var message = message
        if let prefix { message = "\(prefix) - \(message)" }
        if let suffix { message.append(" \(suffix)") }
        print(message)
#endif
    }
}

// MARK: - DecodingError
private extension DecodingError {
    var debugDescription: String {
        switch self {
            case .typeMismatch(let type, let context):
                return "Type mismatch for \(type) at \(context.path): \(context.debugDescription)"
            case .valueNotFound(let type, let context):
                return "Value of type \(type) not found at \(context.path): \(context.debugDescription)"
            case .keyNotFound(let key, let context):
                return "Key '\(key.stringValue)' not found at \(context.path): \(context.debugDescription)"
            case .dataCorrupted(let context):
                return "Data corrupted at \(context.path): \(context.debugDescription)"
            @unknown default:
                return localizedDescription
        }
    }
}

private extension DecodingError.Context {
    var path: String {
        codingPath.isEmpty ? "root" : codingPath.map(\.stringValue).joined(separator: ".")
    }
}
