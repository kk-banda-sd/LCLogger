//
//  LCLogger.log.swift
//  LCLogger
//
//  Created by Kostia Karakai on 27.11.2024.
//

import Foundation

internal struct LCLoggerLog: Identifiable, Hashable {
    
    enum Kind: Hashable {
        case debug
        case warning
        case error
        case construct(Int)
        case destruct(Int)
        case separator
        
        /// Prefix that is prepended to the message both in the console and on the debug screen.
        var messagePrefix: String {
            switch self {
                case .warning: return "⚠️ Warning: "
                case .error: return "‼️ Error: "
                case .debug, .construct, .destruct, .separator: return ""
            }
        }
        
        var isLifecycle: Bool {
            switch self {
                case .construct, .destruct: return true
                case .debug, .warning, .error, .separator: return false
            }
        }
        
        var isIssue: Bool {
            switch self {
                case .warning, .error: return true
                case .debug, .construct, .destruct, .separator: return false
            }
        }
    }
    
    let id = UUID()
    let place: Place
    let date: String
    let kind: Kind
    
    /// Message as it was passed by the caller.
    let rawMessage: String
    /// Message as it is presented, including the severity prefix.
    let message: String
    
    init(message: Any? = nil, type: String, filePath: String, line: Int, kind: Kind = .debug) {
        let rawMessage = message.map { "\($0)" } ?? ""
        self.rawMessage = rawMessage
        self.message = kind.messagePrefix + rawMessage
        self.place = filePath.getPlace(type: type, line: line)
        self.date = Date().lcTimeString
        self.kind = kind
    }
    
    /// Message as shown on the debug screen: lifecycle logs carry their counter here,
    /// because the screen shows the message on its own instead of the whole console line.
    var displayMessage: String {
        switch kind {
            case .construct(let count):
                return message.isEmpty ? "INIT #\(count)" : "INIT #\(count) — \(message)"
            case .destruct(let count):
                return message.isEmpty ? "DEINIT #\(count)" : "DEINIT #\(count) — \(message)"
            case .debug, .warning, .error, .separator:
                return message
        }
    }
    
    var formattedMessage: String {
        switch kind {
            case .debug, .warning, .error, .separator:
                return "\(date) ===\(place.smallPrefix) \(message) ==="
            case .construct(let count):
                return "\(count)    INIT \(place.prefix)" + parenthesizedMessage
            case .destruct(let count):
                return "\(count)  DEINIT \(place.prefix)" + parenthesizedMessage
        }
    }
    
    private var parenthesizedMessage: String {
        message.isEmpty ? "" : " (\(message))"
    }
    
    static func == (lhs: LCLoggerLog, rhs: LCLoggerLog) -> Bool {
        lhs.id == rhs.id
    }
    
    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

internal struct Place: Hashable {
    let value: String
    let type: String
    let line: Int
    let icon: String
    
    init(value: String, type: String, line: Int) {
        self.value = value
        self.type = type
        self.line = line
        self.icon = Icon.icon(for: value)
    }
    
    var rawValue: String { value + type }
    
    var prefix: String {
        var length = icon.count + rawValue.count + 5
        if icon == Icon.fallback { length -= 1 }
        let spacesCount = max(50 - length, 1)
        return String(format: " %@ %@%@===", icon, rawValue, String(repeating: " ", count: spacesCount))
    }
    
    var smallPrefix: String {
        String(format: " %@ %@:%i ===", icon, rawValue, line)
    }
    
    enum Icon: String, CaseIterable {
        case diContainer
        case tabBarController
        case viewController
        case overlayController
        case navigationController
        case rootView
        case viewModel
        case repository
        case userSession
        case session
        case configuration
        case customization
        case keychain
        case useCase
        case textField
        case factory
        case coder
        case manager
        case otherView = "view"
        case cell
        case helper
        case button
        case database
        case snapshot
        case tabBar
        case node
        case engine
        
        static let fallback = "==="
        
        private static let cacheLock = NSLock()
        private static var cache: [String: String] = [:]
        
        /// Resolving an icon means scanning every case, so the result is cached per file name.
        static func icon(for fileName: String) -> String {
            cacheLock.sync {
                if let cached = cache[fileName] { return cached }
                let lowercased = fileName.lowercased()
                let icon = allCases.first { lowercased.contains($0.rawValue.lowercased()) }?.icon ?? fallback
                cache[fileName] = icon
                return icon
            }
        }
        
        var icon: String {
            switch self {
                case .diContainer: return "🫙"
                case .tabBarController, .viewController, .overlayController: return "🎥"
                case .tabBar: return "🗂️"
                case .rootView: return "📺"
                case .otherView: return "🏙️"
                case .cell: return "🏙️"
                case .viewModel: return "🧠"
                case .session: return "💼"
                case .configuration: return "🧾"
                case .customization: return "👕"
                case .keychain: return "🔐"
                case .repository: return "🗄"
                case .useCase: return "🎞"
                case .textField: return "✍️"
                case .userSession: return "🧔🏻‍♂️"
                case .factory: return "🏭"
                case .coder: return "👨‍💻"
                case .navigationController: return "🧭"
                case .manager: return "🤖"
                case .helper: return "🙏"
                case .button: return "⏺️"
                case .database, .snapshot: return "📀"
                case .node: return "🏙️"
                case .engine: return "🔧"
            }
        }
    }
}

// MARK: - String Extensions
private extension String {
    var lastPathComponent: String {
        if #available(iOS 16.0, *) {
            return URL(filePath: self).lastPathComponent
        } else {
            return URL(fileURLWithPath: self).lastPathComponent
        }
    }
    
    var deletingPathExtension: String {
        NSString(string: self).deletingPathExtension
    }
    
    var fileName: String {
        let parts = deletingPathExtension.components(separatedBy: ".")
        guard !parts.isEmpty else { return self }
        var string = ""
        for (index, value) in parts.enumerated() {
            guard let first = value.first else { continue }
            if index == 0 {
                string.append(value)
            } else {
                string.append(first.uppercased() + value.dropFirst())
            }
        }
        return string
    }
    
    func getPlace(type: String, line: Int) -> Place {
        let type = type.isEmpty ? "" : "(\(type))"
        return Place(value: lastPathComponent.fileName, type: type, line: line)
    }
}

// MARK: - Date Extensions
private extension Date {
    /// `DateFormatter` is expensive to create and thread-safe to reuse, so a single instance serves every log.
    static let lcTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()
    
    var lcTimeString: String {
        Date.lcTimeFormatter.string(from: self)
    }
}

// MARK: - NSLock Extensions
internal extension NSLocking {
    func sync<T>(_ body: () throws -> T) rethrows -> T {
        lock()
        defer { unlock() }
        return try body()
    }
}
