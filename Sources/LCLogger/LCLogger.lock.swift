//
//  LCLogger.lock.swift
//  LCLogger
//
//  Created by Kostia Karakai on 06.11.2026.
//

import Foundation

/// A value that can only be read or changed while holding a lock.
///
/// This is the single place where the package vouches for thread safety with
/// `@unchecked Sendable`: the value is private and every access goes through
/// `withLock`, so the conformance can be audited here instead of on every type
/// that owns mutable state. `Mutex` from Synchronization would replace it,
/// but it requires iOS 18.
internal final class LCLockIsolated<Value: Sendable>: @unchecked Sendable {

    private let lock = NSLock()
    private var value: Value

    init(_ value: Value) {
        self.value = value
    }

    func withLock<Result>(_ body: (inout Value) throws -> Result) rethrows -> Result {
        lock.lock()
        defer { lock.unlock() }
        return try body(&value)
    }
}
