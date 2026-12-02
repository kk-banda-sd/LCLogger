# LCLogger

A small logger for iOS apps: readable console output with per-type icons, `INIT`/`DEINIT`
counters for tracking object lifecycles, an in-memory history and an in-app screen
to browse, filter, copy and share the logs.

## Requirements

- iOS 13+ (the log screen needs iOS 14+)
- Xcode 16+ (Swift 6 toolchain). The package compiles in the Swift 6 language mode
  and can be used from both Swift 5 and Swift 6 code.

## Installation

Swift Package Manager:

```swift
.package(url: "https://github.com/kk-banda-sd/LCLogger.git", from: "1.1.0")
```

## Usage

```swift
import LCLogger

let logger = LCLogger.shared()

logger.log("Ride started")
logger.warning("Low battery")
logger.error("Payment failed")
logger.error(error)            // LCLoggerErrorProtocol, DecodingError or localizedDescription
logger.spacer()
```

Every call records the file and line it was made from:

```
14:02:11 === 🧠 RideViewModel:42 === Ride started ===
```

### Object lifecycle

```swift
final class RideViewModel {
    init() { logger.construct() }
    deinit { logger.destruct() }
}
```

```
1    INIT  🧠 RideViewModel                               ===
1  DEINIT  🧠 RideViewModel                               ===
```

### Configuration

- `LCLogger.shared(prefix:suffix:)` returns one instance per prefix/suffix pair,
  so lifecycle counters keep counting across call sites.
- `type:` adds a label after the file name: `logger.log("Loaded", type: "Cache")`.
- `logger.enabled = false` turns an instance off: nothing is printed or stored.
- Console output is printed in `DEBUG` builds only; the history is collected in every build.
- Conform your errors to `LCLoggerErrorProtocol` to control what `error(_:)` prints.

### History

```swift
LCLogger.historyLimit = 5_000   // default: 2000, oldest logs are dropped first
LCLogger.clearHistory()
```

## Log screen

The screen shows the collected history and follows new logs as they arrive.
It has a text filter, *All / Issues / Lifecycle* scopes, copy on tap, a context menu
(copy, filter by file, share) and a menu that copies or shares the logs on screen —
all of them, or only those left by the filter — and clears the history.

### UIKit

```swift
logger.showDebug(on: viewController)   // iOS 14+, @MainActor
```

### SwiftUI

```swift
struct SettingsView: View {
    @State private var isLogsPresented = false

    var body: some View {
        Button("Logs") { isLogsPresented = true }
            .sheet(isPresented: $isLogsPresented) {
                LCLoggerView()
            }
    }
}
```

`LCLoggerView` (iOS 14+) brings its own navigation bar, so present it modally
(`.sheet` or `.fullScreenCover`) rather than pushing it onto a `NavigationStack`.
On iOS 15+ its close button uses SwiftUI's `dismiss`, so `isPresented` is reset;
on iOS 14 the screen dismisses itself through UIKit.

## Swift 6 and strict concurrency

`LCLogger` is `Sendable`, and its methods are synchronous and nonisolated:
call them from any thread or actor without `await`, and keep the logger in a global constant.

```swift
// Before 1.1.0
nonisolated(unsafe) let logger = LCLogger.shared()

// 1.1.0+
public let logger = LCLogger.shared()
```

In a module with default `MainActor` isolation (`defaultIsolation(MainActor.self)`)
a global constant is isolated to the main actor too. Mark it `nonisolated`
to keep logging from background code synchronous:

```swift
nonisolated public let logger = LCLogger.shared()
```

The message is turned into a `String` right in the call, so logging non-`Sendable`
values is fine. `showDebug(on:)` and `LCLoggerView` are `@MainActor`.

### Facades

Call sites are captured with `#fileID` ("Module/File.swift"). A facade should
forward the caller's location instead of its own:

```swift
func log(_ message: Any, filePath: String = #fileID, line: Int = #line) {
    logger.log(message, filePath: filePath, line: line)
}
```

Absolute paths from `#file` or `#filePath` are still accepted.

## Demo

`Demo/LCLoggerDemo` (Swift 5 language mode) streams sample logs and opens the screen
both through `showDebug(on:)` and through a SwiftUI `.sheet` with `LCLoggerView`.

## Changelog

### 1.1.0

- The package compiles in the Swift 6 language mode (`swift-tools-version: 6.0`, Xcode 16+ required).
- `LCLogger` is `Sendable`: it can be stored in a global `let` without `nonisolated(unsafe)`.
- New `LCLoggerView` to show the log screen from SwiftUI.
- `showDebug(on:)` is `@MainActor`.
- Call sites are captured with `#fileID` instead of `#file`; the output is unchanged.
- Fixed: a lifecycle counter could advance for a log that was then dropped
  when the logger was being disabled at the same moment.
- Fixed: unsatisfiable constraint warnings logged by the log screen cells.
- A disabled logger no longer builds the log before discarding it.
