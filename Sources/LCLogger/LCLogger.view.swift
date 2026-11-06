//
//  LCLogger.view.swift
//  LCLogger
//
//  Created by Kostia Karakai on 06.11.2026.
//

import SwiftUI
import UIKit

/// SwiftUI version of the screen that `showDebug(on:)` presents: the collected logs
/// with filtering, scopes, copying and sharing, wrapped in its own navigation bar.
///
/// Meant for modal presentation:
/// ```swift
/// .sheet(isPresented: $isLogsPresented) {
///     LCLoggerView()
/// }
/// ```
@available(iOS 14.0, *)
@MainActor
public struct LCLoggerView: UIViewControllerRepresentable {

    public init() {}

    public func makeUIViewController(context: Context) -> UINavigationController {
        let viewController = LCLoggerViewController()
        viewController.onClose = closeAction(in: context.environment)
        return UINavigationController(rootViewController: viewController)
    }

    public func updateUIViewController(_ navigationController: UINavigationController, context: Context) {
        let viewController = navigationController.viewControllers.first as? LCLoggerViewController
        viewController?.onClose = closeAction(in: context.environment)
    }
}

// MARK: - Private Methods
@available(iOS 14.0, *)
private extension LCLoggerView {
    /// Closing through `DismissAction` lets SwiftUI update the presentation state itself
    /// (`isPresented`, `item`). It exists since iOS 15; on iOS 14 the screen falls back to
    /// dismissing itself through UIKit, the same way it does when shown by `showDebug(on:)`.
    func closeAction(in environment: EnvironmentValues) -> (@MainActor () -> Void)? {
        guard #available(iOS 15.0, *) else { return nil }
        let dismiss = environment.dismiss
        return { dismiss() }
    }
}
