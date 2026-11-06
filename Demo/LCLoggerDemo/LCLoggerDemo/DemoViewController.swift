//
//  DemoViewController.swift
//  LCLoggerDemo
//
//  Created by Kostia Karakai on 06.11.2026.
//

import UIKit
import SwiftUI
import LCLogger

/// Opens the log screen both ways a host app can: UIKit `showDebug(on:)`
/// and SwiftUI `.sheet { LCLoggerView() }` hosted in a `UIHostingController`.
final class DemoViewController: UIViewController {

    override func viewDidLoad() {
        super.viewDidLoad()

        view.backgroundColor = .systemBackground
        setupUI()
    }
}

// MARK: - Private Methods
private extension DemoViewController {
    func setupUI() {
        var configuration = UIButton.Configuration.filled()
        configuration.title = "UIKit: showDebug(on:)"
        let uikitButton = UIButton(
            configuration: configuration,
            primaryAction: UIAction { [weak self] _ in lcLogger.showDebug(on: self) }
        )

        let hostingController = UIHostingController(rootView: DemoSwiftUIView())
        hostingController.sizingOptions = .intrinsicContentSize
        hostingController.view.backgroundColor = .clear
        addChild(hostingController)

        let stackView = UIStackView(arrangedSubviews: [uikitButton, hostingController.view])
        stackView.axis = .vertical
        stackView.alignment = .center
        stackView.spacing = 16
        stackView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stackView)
        NSLayoutConstraint.activate([
            stackView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            stackView.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
        hostingController.didMove(toParent: self)
    }
}

// MARK: - DemoSwiftUIView
/// The way a SwiftUI app shows the logs: closing the sheet with the close button
/// and then opening it again checks that `isPresented` stays in sync.
private struct DemoSwiftUIView: View {

    @State private var isLogsPresented = false

    var body: some View {
        Button("SwiftUI: .sheet { LCLoggerView() }") {
            isLogsPresented = true
        }
        .buttonStyle(.borderedProminent)
        .sheet(isPresented: $isLogsPresented) {
            LCLoggerView()
        }
    }
}
