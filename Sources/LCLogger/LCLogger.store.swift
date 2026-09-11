//
//  LCLogger.store.swift
//  LCLogger
//
//  Created by Kostia Karakai on 27.11.2024.
//

import Foundation
import Combine

/// Thread-safe, size-limited history of logs shown on the debug screen.
///
/// Logs are appended from any thread, so every access goes through a serial queue.
/// Changes are published as a signal instead of the whole array: subscribers throttle
/// it and pull a snapshot, which keeps appends free of copy-on-write copies.
internal final class LCLoggerStore: @unchecked Sendable {
    
    static let shared = LCLoggerStore()
    
    static let defaultLimit = 2_000
    
    private let queue = DispatchQueue(label: "com.lclogger.store")
    private let changesSubject = PassthroughSubject<Void, Never>()
    private var buffer: [LCLoggerLog] = []
    private var storedLimit = LCLoggerStore.defaultLimit
    
    private init() {}
    
    var changes: AnyPublisher<Void, Never> {
        changesSubject.eraseToAnyPublisher()
    }
    
    var logs: [LCLoggerLog] {
        queue.sync { buffer }
    }
    
    /// Maximum number of logs kept in memory. Older entries are dropped first.
    var limit: Int {
        get { queue.sync { storedLimit } }
        set {
            queue.async {
                self.storedLimit = max(1, newValue)
                self.trimIfNeeded()
                self.changesSubject.send()
            }
        }
    }
    
    func append(_ log: LCLoggerLog) {
        queue.async {
            self.buffer.append(log)
            self.trimIfNeeded()
            self.changesSubject.send()
        }
    }
    
    func clear() {
        queue.async {
            self.buffer.removeAll()
            self.changesSubject.send()
        }
    }
    
    /// Trimming a single element per append would copy the whole buffer every time,
    /// so the buffer is allowed to overshoot and is then cut back in one go.
    private func trimIfNeeded() {
        let slack = max(1, storedLimit / 4)
        guard buffer.count >= storedLimit + slack else { return }
        buffer.removeFirst(buffer.count - storedLimit)
    }
}
