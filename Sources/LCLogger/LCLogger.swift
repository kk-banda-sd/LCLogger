import UIKit

public protocol LCLoggerErrorProtocol {
    var errorMessage: String { get }
}

public final class LCLogger {
    
    /// Turns the logger off completely: nothing is printed and nothing is stored.
    public var enabled: Bool {
        get { lock.sync { storedEnabled } }
        set { lock.sync { storedEnabled = newValue } }
    }
    
    private let output: LogOutput
    private let lock = NSLock()
    private var storedEnabled = true
    private var countOfInit = 0
    private var countOfDeinit = 0
    
    private init(prefix: String?, suffix: String?) {
        output = LogOutput(prefix: prefix, suffix: suffix)
    }
    
    public func construct(_ message: Any? = nil, type: String = "", filePath: String = #file, line: Int = #line) {
        guard enabled else { return }
        write(LCLoggerLog(message: message, type: type, filePath: filePath, line: line, kind: .construct(nextInitCount())))
    }
    
    public func destruct(_ message: Any? = nil, type: String = "", filePath: String = #file, line: Int = #line) {
        guard enabled else { return }
        write(LCLoggerLog(message: message, type: type, filePath: filePath, line: line, kind: .destruct(nextDeinitCount())))
    }
    
    public func log(_ message: Any, type: String = "", filePath: String = #file, line: Int = #line) {
        write(LCLoggerLog(message: message, type: type, filePath: filePath, line: line, kind: .debug))
    }
    
    public func warning(_ message: Any, type: String = "", filePath: String = #file, line: Int = #line) {
        write(LCLoggerLog(message: message, type: type, filePath: filePath, line: line, kind: .warning))
    }
    
    public func error(_ error: Error, type: String = "", filePath: String = #file, line: Int = #line) {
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
    
    public func error(_ error: String, type: String = "", filePath: String = #file, line: Int = #line) {
        write(LCLoggerLog(message: error, type: type, filePath: filePath, line: line, kind: .error))
    }
    
    public func spacer(filePath: String = #file, line: Int = #line) {
        write(LCLoggerLog(message: "-=-=-=-=-=-=-=-=-=-=-=-=-=-=-", type: "", filePath: filePath, line: line, kind: .separator))
    }
    
    @available(iOS 14.0, *)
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
        return instancesLock.sync {
            if let instance = instances[key] { return instance }
            let instance = LCLogger(prefix: prefix, suffix: suffix)
            instances[key] = instance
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

// MARK: - Private Methods
private extension LCLogger {
    private static let instancesLock = NSLock()
    private static var instances: [String: LCLogger] = [:]
    
    func write(_ log: LCLoggerLog) {
        guard enabled else { return }
        output.write(log.formattedMessage)
        LCLoggerStore.shared.append(log)
    }
    
    func nextInitCount() -> Int {
        lock.sync {
            countOfInit += 1
            return countOfInit
        }
    }
    
    func nextDeinitCount() -> Int {
        lock.sync {
            countOfDeinit += 1
            return countOfDeinit
        }
    }
}

// MARK: - LogOutput
private struct LogOutput {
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
