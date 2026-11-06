//
//  LCLogger.cell.swift
//  LCLogger
//
//  Created by Kostia Karakai on 27.11.2024.
//

import UIKit

final class LCLoggerCell: UITableViewCell {

    static let reuseIdentifier = "LCLoggerCell"

    private let accentView = UIView()
    private let titleLabel = UILabel()
    private let messageLabel = UILabel()
    private let dateLabel = UILabel()
    private let titlesStackView = UIStackView()
    private let stackView = UIStackView()

    // MARK: - Initialization
    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        constructHierarchy()
        activateConstraints()
        styleView()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Configuration
    func configure(with log: LCLoggerLog, query: String) {
        let style = Style(kind: log.kind)

        titleLabel.attributedText = attributedText(
            log.place.smallPrefix,
            font: .monospacedSystemFont(ofSize: 12, weight: .semibold),
            color: style.titleColor,
            query: query
        )
        messageLabel.attributedText = attributedText(
            log.displayMessage,
            font: .monospacedSystemFont(ofSize: 12, weight: .regular),
            color: style.messageColor,
            query: query
        )
        messageLabel.isHidden = log.displayMessage.isEmpty
        dateLabel.text = log.date
        accentView.backgroundColor = style.accentColor
        contentView.backgroundColor = style.backgroundColor
    }
}

// MARK: - Style
private extension LCLoggerCell {
    struct Style {
        let accentColor: UIColor
        let backgroundColor: UIColor
        let titleColor: UIColor
        let messageColor: UIColor

        init(kind: LCLoggerLog.Kind) {
            switch kind {
                case .error:
                    accentColor = .systemRed
                    backgroundColor = UIColor.systemRed.withAlphaComponent(0.08)
                    titleColor = .systemRed
                    messageColor = .label
                case .warning:
                    accentColor = .systemOrange
                    backgroundColor = UIColor.systemOrange.withAlphaComponent(0.08)
                    titleColor = .systemOrange
                    messageColor = .label
                case .construct, .destruct:
                    accentColor = .systemTeal
                    backgroundColor = .clear
                    titleColor = .systemTeal
                    messageColor = .label
                case .debug, .separator:
                    accentColor = .clear
                    backgroundColor = .clear
                    titleColor = .secondaryLabel
                    messageColor = .label
            }
        }
    }
}

// MARK: - Private Methods
private extension LCLoggerCell {
    func constructHierarchy() {
        contentView.addSubview(accentView)
        contentView.addSubview(stackView)
        stackView.addArrangedSubview(titlesStackView)
        stackView.addArrangedSubview(dateLabel)
        titlesStackView.addArrangedSubview(titleLabel)
        titlesStackView.addArrangedSubview(messageLabel)
    }

    func activateConstraints() {
        accentView.translatesAutoresizingMaskIntoConstraints = false
        stackView.translatesAutoresizingMaskIntoConstraints = false
        // UIKit also sizes cells at zero width ('fittingSizeHTarget') before the table has a frame,
        // where 16 + content + 16 cannot fit. A non-required trailing edge gives way there
        // silently instead of logging unsatisfiable constraints, and holds at any real width.
        let stackViewTrailing = stackView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16)
        stackViewTrailing.priority = .required - 1
        NSLayoutConstraint.activate([
            accentView.topAnchor.constraint(equalTo: contentView.topAnchor),
            accentView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            accentView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            accentView.widthAnchor.constraint(equalToConstant: 3),

            stackView.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            stackView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            stackViewTrailing,
            stackView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10)
        ])
    }

    func styleView() {
        selectionStyle = .default
        titleLabel.numberOfLines = 0
        messageLabel.numberOfLines = 0
        dateLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        dateLabel.textColor = .tertiaryLabel
        dateLabel.setContentHuggingPriority(.required, for: .horizontal)
        dateLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        stackView.spacing = 8
        stackView.axis = .horizontal
        stackView.alignment = .top
        titlesStackView.axis = .vertical
        titlesStackView.spacing = 3
    }

    /// Highlights every occurrence of the query, not just the first one.
    func attributedText(_ string: String, font: UIFont, color: UIColor, query: String) -> NSAttributedString {
        let attributedString = NSMutableAttributedString(
            string: string,
            attributes: [.font: font, .foregroundColor: color]
        )
        guard !query.isEmpty else { return attributedString }
        let nsString = string as NSString
        var searchRange = NSRange(location: 0, length: nsString.length)
        while searchRange.length > 0 {
            let found = nsString.range(of: query, options: [.caseInsensitive, .diacriticInsensitive], range: searchRange)
            guard found.location != NSNotFound, found.length > 0 else { break }
            attributedString.addAttributes(
                [.backgroundColor: UIColor.systemYellow.withAlphaComponent(0.35), .foregroundColor: UIColor.label],
                range: found
            )
            let next = found.location + found.length
            searchRange = NSRange(location: next, length: nsString.length - next)
        }
        return attributedString
    }
}
