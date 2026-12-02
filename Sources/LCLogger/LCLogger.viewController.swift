//
//  LCLogger.viewController.swift
//  LCLogger
//
//  Created by Kostia Karakai on 26.11.2024.
//

import UIKit
import Combine

@available(iOS 14.0, *)
@MainActor
final class LCLoggerViewController: UIViewController {

    private enum Section: Sendable {
        case main
    }

    /// The query is a part of the item identity: changing it re-renders the rows with new highlighting.
    private struct Row: Hashable, Sendable {
        let log: LCLoggerLog
        let query: String
    }

    private enum Scope: Int, CaseIterable {
        case all, issues, lifecycle

        var title: String {
            switch self {
                case .all: return "All"
                case .issues: return "Issues"
                case .lifecycle: return "Lifecycle"
            }
        }

        func matches(_ log: LCLoggerLog) -> Bool {
            switch self {
                case .all: return true
                case .issues: return log.kind.isIssue
                case .lifecycle: return log.kind.isLifecycle
            }
        }
    }

    /// Called by the close button instead of `dismiss(animated:)` when the screen
    /// is hosted by SwiftUI, which owns the presentation and its state.
    var onClose: (@MainActor () -> Void)?

    private let tableView = UITableView(frame: .zero, style: .plain)
    private let searchController = UISearchController(searchResultsController: nil)
    private let scrollToBottomButton = UIButton(type: .system)
    private let emptyLabel = UILabel()
    private let toastLabel = ToastLabel()

    private lazy var dataSource = makeDataSource()
    private lazy var menuButton = UIBarButtonItem(
        image: UIImage(systemName: "ellipsis.circle"),
        menu: makeMenu()
    )

    private var allLogs: [LCLoggerLog] = []
    private var rows: [Row] = []
    private var query = ""
    private var scope: Scope = .all
    private var isPinnedToBottom = true
    private var toastWorkItem: DispatchWorkItem?
    private var subscriptions = Set<AnyCancellable>()

    override func viewDidLoad() {
        super.viewDidLoad()

        setupUI()
        bind()
        reloadFromStore()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        updateScrollToBottomButton()
    }
}

// MARK: - UITableViewDelegate
@available(iOS 14.0, *)
extension LCLoggerViewController: UITableViewDelegate {
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard let row = dataSource.itemIdentifier(for: indexPath) else { return }
        copy(row.log.formattedMessage, confirmation: "Log copied")
    }

    func tableView(
        _ tableView: UITableView,
        contextMenuConfigurationForRowAt indexPath: IndexPath,
        point: CGPoint
    ) -> UIContextMenuConfiguration? {
        guard let row = dataSource.itemIdentifier(for: indexPath) else { return nil }
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            UIMenu(children: [
                UIAction(title: "Copy", image: UIImage(systemName: "doc.on.doc")) { _ in
                    self?.copy(row.log.formattedMessage, confirmation: "Log copied")
                },
                UIAction(title: "Filter by \(row.log.place.rawValue)", image: UIImage(systemName: "line.3.horizontal.decrease")) { _ in
                    self?.apply(query: row.log.place.rawValue)
                },
                UIAction(title: "Share", image: UIImage(systemName: "square.and.arrow.up")) { _ in
                    self?.share([row.log.formattedMessage], from: nil)
                }
            ])
        }
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard scrollView.isDragging || scrollView.isDecelerating else { return }
        setPinnedToBottom(isScrolledToBottom)
    }
}

// MARK: - UISearchResultsUpdating
@available(iOS 14.0, *)
extension LCLoggerViewController: UISearchResultsUpdating {
    func updateSearchResults(for searchController: UISearchController) {
        let query = searchController.searchBar.text ?? ""
        let scope = Scope(rawValue: searchController.searchBar.selectedScopeButtonIndex) ?? .all
        guard query != self.query || scope != self.scope else { return }
        self.query = query
        self.scope = scope
        updateMenu()
        applySnapshot()
    }
}

// MARK: - Binding
@available(iOS 14.0, *)
private extension LCLoggerViewController {
    func bind() {
        LCLoggerStore
            .shared
            .changes
            .throttle(for: .milliseconds(300), scheduler: DispatchQueue.main, latest: true)
            .sink { [weak self] in self?.reloadFromStore() }
            .store(in: &subscriptions)
    }

    func reloadFromStore() {
        allLogs = LCLoggerStore.shared.logs
        applySnapshot()
    }

    /// Updates are never animated: logs arrive several times per second and an animated
    /// diff combined with an animated scroll makes the list jitter without a pause.
    func applySnapshot() {
        rows = allLogs
            .filter { scope.matches($0) && matches(query: query, log: $0) }
            .map { Row(log: $0, query: query) }

        var snapshot = NSDiffableDataSourceSnapshot<Section, Row>()
        snapshot.appendSections([.main])
        snapshot.appendItems(rows, toSection: .main)

        let shouldScrollToBottom = isPinnedToBottom
        dataSource.apply(snapshot, animatingDifferences: false) { [weak self] in
            guard let self else { return }
            updateTitle()
            updateEmptyState()
            if shouldScrollToBottom { scrollToBottom(animated: false) }
            updateScrollToBottomButton()
        }
    }

    /// Matches exactly the text the cell highlights, so a found row is always a visibly found row.
    func matches(query: String, log: LCLoggerLog) -> Bool {
        guard !query.isEmpty else { return true }
        return log.displayMessage.localizedCaseInsensitiveContains(query)
            || log.place.smallPrefix.localizedCaseInsensitiveContains(query)
    }

    func apply(query: String) {
        self.query = query
        searchController.searchBar.text = query
        updateMenu()
        applySnapshot()
    }
}

// MARK: - Actions
@available(iOS 14.0, *)
private extension LCLoggerViewController {
    /// Copy and Share always take the visible rows, so with a filter on
    /// the titles say so, and Clear makes clear it still removes everything.
    func makeMenu() -> UIMenu {
        UIMenu(children: [
            UIAction(title: isFiltered ? "Copy Filtered" : "Copy All", image: UIImage(systemName: "doc.on.doc")) { [weak self] _ in
                guard let self else { return }
                copy(visibleLogsText, confirmation: "\(rows.count) log\(rows.count == 1 ? "" : "s") copied")
            },
            UIAction(title: isFiltered ? "Share Filtered" : "Share", image: UIImage(systemName: "square.and.arrow.up")) { [weak self] _ in
                guard let self else { return }
                share([visibleLogsText], from: menuButton)
            },
            UIAction(title: isFiltered ? "Clear All" : "Clear", image: UIImage(systemName: "trash"), attributes: .destructive) { [weak self] _ in
                self?.confirmClear()
            }
        ])
    }

    /// Rebuilt only when the filter changes, not on every incoming log.
    func updateMenu() {
        menuButton.menu = makeMenu()
    }

    var isFiltered: Bool {
        !query.isEmpty || scope != .all
    }

    var visibleLogsText: String {
        rows.map(\.log.formattedMessage).joined(separator: "\n")
    }

    func copy(_ text: String, confirmation: String) {
        guard !text.isEmpty else { return }
        UIPasteboard.general.string = text
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        showToast(confirmation)
    }

    func share(_ items: [Any], from barButtonItem: UIBarButtonItem?) {
        let activityViewController = UIActivityViewController(activityItems: items, applicationActivities: nil)
        activityViewController.popoverPresentationController?.barButtonItem = barButtonItem ?? menuButton
        present(activityViewController, animated: true)
    }

    func confirmClear() {
        let alert = UIAlertController(
            title: "Clear logs?",
            message: "All \(allLogs.count) collected logs will be removed.",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Clear", style: .destructive) { _ in
            LCLogger.clearHistory()
        })
        present(alert, animated: true)
    }

    @objc func closeTapped() {
        if let onClose {
            onClose()
        } else {
            dismiss(animated: true)
        }
    }

    @objc func scrollToBottomTapped() {
        setPinnedToBottom(true)
        scrollToBottom(animated: true)
    }
}

// MARK: - Scrolling
@available(iOS 14.0, *)
private extension LCLoggerViewController {
    var isScrolledToBottom: Bool {
        let visibleBottom = tableView.contentOffset.y + tableView.bounds.height - tableView.adjustedContentInset.bottom
        return visibleBottom >= tableView.contentSize.height - 24
    }

    func setPinnedToBottom(_ isPinned: Bool) {
        guard isPinnedToBottom != isPinned else { return }
        isPinnedToBottom = isPinned
        updateScrollToBottomButton()
    }

    func scrollToBottom(animated: Bool) {
        guard let indexPath = tableView.lastRowIndexPath else { return }
        tableView.scrollToRow(at: indexPath, at: .bottom, animated: animated)
    }

    func updateScrollToBottomButton() {
        let isHidden = isPinnedToBottom || rows.isEmpty
        guard scrollToBottomButton.alpha != (isHidden ? 0 : 1) else { return }
        UIView.animate(withDuration: 0.2) {
            self.scrollToBottomButton.alpha = isHidden ? 0 : 1
            self.scrollToBottomButton.transform = isHidden ? CGAffineTransform(scaleX: 0.7, y: 0.7) : .identity
        }
    }
}

// MARK: - UI
@available(iOS 14.0, *)
private extension LCLoggerViewController {
    private func makeDataSource() -> UITableViewDiffableDataSource<Section, Row> {
        let dataSource = UITableViewDiffableDataSource<Section, Row>(tableView: tableView) { tableView, indexPath, row in
            guard let cell = tableView.dequeueReusableCell(
                withIdentifier: LCLoggerCell.reuseIdentifier,
                for: indexPath
            ) as? LCLoggerCell else {
                return UITableViewCell()
            }
            cell.configure(with: row.log, query: row.query)
            return cell
        }
        return dataSource
    }

    func setupUI() {
        view.backgroundColor = .systemBackground
        setupNavigationBar()
        setupTableView()
        setupEmptyLabel()
        setupScrollToBottomButton()
        setupToastLabel()
    }

    func setupNavigationBar() {
        updateTitle()
        navigationItem.leftBarButtonItem = menuButton
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            systemItem: .close,
            primaryAction: UIAction { [weak self] _ in self?.closeTapped() }
        )

        searchController.searchResultsUpdater = self
        searchController.obscuresBackgroundDuringPresentation = false
        // By default an active search hides the navigation bar, and the search stays active
        // while the field has text, which took the menu (Copy, Share, Clear) and Close away
        // exactly when a filter is applied.
        searchController.hidesNavigationBarDuringPresentation = false
        // With the bar kept visible, the search's own Cancel would sit next to Close;
        // the field's clear button already resets the filter.
        searchController.automaticallyShowsCancelButton = false
        searchController.automaticallyShowsScopeBar = false
        searchController.searchBar.placeholder = "Filter"
        searchController.searchBar.autocapitalizationType = .none
        searchController.searchBar.autocorrectionType = .no
        searchController.searchBar.scopeButtonTitles = Scope.allCases.map(\.title)
        searchController.searchBar.showsScopeBar = true
        navigationItem.searchController = searchController
        navigationItem.hidesSearchBarWhenScrolling = false
        if #available(iOS 16.0, *) {
            // Keeps the search field under the title on every OS version, so the
            // bottom-right corner stays free for the scroll-to-bottom button.
            navigationItem.preferredSearchBarPlacement = .stacked
        }
        definesPresentationContext = true
    }

    func setupTableView() {
        tableView.register(LCLoggerCell.self, forCellReuseIdentifier: LCLoggerCell.reuseIdentifier)
        tableView.delegate = self
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 64
        tableView.separatorInset = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 0)
        tableView.keyboardDismissMode = .interactive
        tableView.tableFooterView = UIView()
        _ = dataSource

        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    func setupEmptyLabel() {
        emptyLabel.font = .preferredFont(forTextStyle: .subheadline)
        emptyLabel.textColor = .secondaryLabel
        emptyLabel.textAlignment = .center
        emptyLabel.numberOfLines = 0
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)
        NSLayoutConstraint.activate([
            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            emptyLabel.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 32),
            emptyLabel.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -32)
        ])
    }

    func setupScrollToBottomButton() {
        let configuration = UIImage.SymbolConfiguration(pointSize: 16, weight: .semibold)
        scrollToBottomButton.setImage(UIImage(systemName: "arrow.down", withConfiguration: configuration), for: .normal)
        scrollToBottomButton.tintColor = .white
        scrollToBottomButton.backgroundColor = .systemBlue
        scrollToBottomButton.layer.cornerRadius = 22
        scrollToBottomButton.layer.shadowColor = UIColor.black.cgColor
        scrollToBottomButton.layer.shadowOpacity = 0.2
        scrollToBottomButton.layer.shadowRadius = 8
        scrollToBottomButton.layer.shadowOffset = CGSize(width: 0, height: 4)
        scrollToBottomButton.alpha = 0
        scrollToBottomButton.transform = CGAffineTransform(scaleX: 0.7, y: 0.7)
        scrollToBottomButton.addTarget(self, action: #selector(scrollToBottomTapped), for: .touchUpInside)

        scrollToBottomButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollToBottomButton)
        NSLayoutConstraint.activate([
            scrollToBottomButton.widthAnchor.constraint(equalToConstant: 44),
            scrollToBottomButton.heightAnchor.constraint(equalToConstant: 44),
            scrollToBottomButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            scrollToBottomButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16)
        ])
    }

    func setupToastLabel() {
        toastLabel.font = .preferredFont(forTextStyle: .footnote)
        toastLabel.textColor = .systemBackground
        toastLabel.backgroundColor = UIColor.label.withAlphaComponent(0.85)
        toastLabel.textAlignment = .center
        toastLabel.layer.cornerRadius = 16
        toastLabel.layer.masksToBounds = true
        toastLabel.alpha = 0

        toastLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(toastLabel)
        NSLayoutConstraint.activate([
            toastLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            toastLabel.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -24)
        ])
    }

    func updateTitle() {
        title = rows.isEmpty ? "Logs" : "Logs · \(rows.count)"
    }

    func updateEmptyState() {
        emptyLabel.isHidden = !rows.isEmpty
        guard rows.isEmpty else { return }
        if allLogs.isEmpty {
            emptyLabel.text = "No logs yet"
        } else if query.isEmpty {
            emptyLabel.text = "Nothing in \(scope.title.lowercased())"
        } else {
            emptyLabel.text = "Nothing matches “\(query)”"
        }
    }

    func showToast(_ text: String) {
        toastWorkItem?.cancel()
        toastLabel.text = text
        UIView.animate(withDuration: 0.2) { self.toastLabel.alpha = 1 }
        let workItem = DispatchWorkItem { [weak self] in
            UIView.animate(withDuration: 0.3) { self?.toastLabel.alpha = 0 }
        }
        toastWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: workItem)
    }
}

// MARK: - ToastLabel
private final class ToastLabel: UILabel {
    private let insets = UIEdgeInsets(top: 9, left: 16, bottom: 9, right: 16)

    override func drawText(in rect: CGRect) {
        super.drawText(in: rect.inset(by: insets))
    }

    override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        return CGSize(
            width: size.width + insets.left + insets.right,
            height: size.height + insets.top + insets.bottom
        )
    }
}

// MARK: - UITableView
private extension UITableView {
    var lastRowIndexPath: IndexPath? {
        guard numberOfSections > 0 else { return nil }
        let section = numberOfSections - 1
        let rows = numberOfRows(inSection: section)
        guard rows > 0 else { return nil }
        return IndexPath(row: rows - 1, section: section)
    }
}
