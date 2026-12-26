//
//  CandidateDeletionConfirmationView.swift
//
//
//  Created by Codex on 2026/5/4.
//

import UIKit

final class CandidateDeletionConfirmationView: UIControl {
  private let candidate: CandidateSuggestion
  private let onLowerFrequency: () -> Bool
  private let onDelete: () -> Bool

  private let containerView = UIView()
  private let titleLabel = UILabel()
  private let messageLabel = UILabel()
  private let cancelButton = UIButton(type: .system)
  private let lowerFrequencyButton = UIButton(type: .system)
  private let deleteButton = UIButton(type: .system)

  private init(
    candidate: CandidateSuggestion,
    onLowerFrequency: @escaping () -> Bool,
    onDelete: @escaping () -> Bool
  ) {
    self.candidate = candidate
    self.onLowerFrequency = onLowerFrequency
    self.onDelete = onDelete
    super.init(frame: .zero)
    setup()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  static func present(
    from sourceView: UIView,
    anchorRect: CGRect,
    candidate: CandidateSuggestion,
    onLowerFrequency: @escaping () -> Bool,
    onDelete: @escaping () -> Bool
  ) {
    let hostView = sourceView.window ?? sourceView
    hostView.subviews
      .compactMap { $0 as? CandidateDeletionConfirmationView }
      .forEach { $0.removeFromSuperview() }

    let confirmationView = CandidateDeletionConfirmationView(
      candidate: candidate,
      onLowerFrequency: onLowerFrequency,
      onDelete: onDelete
    )
    confirmationView.frame = hostView.bounds
    confirmationView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    hostView.addSubview(confirmationView)

    let convertedAnchorRect = sourceView.convert(anchorRect, to: hostView)
    confirmationView.positionContainer(anchorRect: convertedAnchorRect)
  }

  override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
    guard let point = touches.first?.location(in: self), !containerView.frame.contains(point) else {
      super.touchesEnded(touches, with: event)
      return
    }
    dismiss()
  }
}

private extension CandidateDeletionConfirmationView {
  func setup() {
    backgroundColor = .clear

    containerView.translatesAutoresizingMaskIntoConstraints = false
    containerView.backgroundColor = UIColor { traitCollection in
      traitCollection.userInterfaceStyle == .dark
        ? UIColor(red: 0.12, green: 0.12, blue: 0.13, alpha: 0.98)
        : UIColor(red: 1.00, green: 1.00, blue: 1.00, alpha: 0.98)
    }
    containerView.layer.cornerRadius = 14
    containerView.layer.borderWidth = 0.5
    containerView.layer.borderColor = UIColor.separator.cgColor
    containerView.layer.shadowColor = UIColor.black.cgColor
    containerView.layer.shadowOpacity = 0.18
    containerView.layer.shadowRadius = 12
    containerView.layer.shadowOffset = CGSize(width: 0, height: 6)

    titleLabel.text = "候选词操作"
    titleLabel.font = .preferredFont(forTextStyle: .headline)
    titleLabel.textColor = .label
    titleLabel.textAlignment = .center

    messageLabel.text = candidate.title
    messageLabel.font = .preferredFont(forTextStyle: .subheadline)
    messageLabel.textColor = .secondaryLabel
    messageLabel.textAlignment = .center
    messageLabel.lineBreakMode = .byTruncatingMiddle

    cancelButton.setTitle("取消", for: .normal)
    cancelButton.titleLabel?.font = .preferredFont(forTextStyle: .body)
    cancelButton.addTarget(self, action: #selector(cancelTapped), for: .touchUpInside)

    lowerFrequencyButton.setTitle("降频", for: .normal)
    lowerFrequencyButton.setTitleColor(.systemOrange, for: .normal)
    lowerFrequencyButton.titleLabel?.font = .preferredFont(forTextStyle: .body)
    lowerFrequencyButton.addTarget(self, action: #selector(lowerFrequencyTapped), for: .touchUpInside)

    deleteButton.setTitle("删除", for: .normal)
    deleteButton.setTitleColor(.systemRed, for: .normal)
    deleteButton.titleLabel?.font = .preferredFont(forTextStyle: .body)
    deleteButton.addTarget(self, action: #selector(deleteTapped), for: .touchUpInside)

    let buttonStack = UIStackView(arrangedSubviews: [cancelButton, lowerFrequencyButton, deleteButton])
    buttonStack.axis = .horizontal
    buttonStack.distribution = .fillEqually
    buttonStack.spacing = 8

    let stackView = UIStackView(arrangedSubviews: [titleLabel, messageLabel, buttonStack])
    stackView.translatesAutoresizingMaskIntoConstraints = false
    stackView.axis = .vertical
    stackView.spacing = 12
    stackView.layoutMargins = UIEdgeInsets(top: 14, left: 16, bottom: 14, right: 16)
    stackView.isLayoutMarginsRelativeArrangement = true

    addSubview(containerView)
    containerView.addSubview(stackView)

    NSLayoutConstraint.activate([
      stackView.topAnchor.constraint(equalTo: containerView.topAnchor),
      stackView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor),
      stackView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
      stackView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
      cancelButton.heightAnchor.constraint(equalToConstant: 36),
      lowerFrequencyButton.heightAnchor.constraint(equalToConstant: 36),
      deleteButton.heightAnchor.constraint(equalToConstant: 36),
    ])
  }

  func positionContainer(anchorRect: CGRect) {
    let horizontalMargin: CGFloat = 12
    let maxWidth = max(180, min(300, bounds.width - horizontalMargin * 2))
    let estimatedHeight: CGFloat = 128
    let preferredTop = anchorRect.maxY + 8
    let top = preferredTop + estimatedHeight <= bounds.height
      ? preferredTop
      : max(8, anchorRect.minY - estimatedHeight - 8)
    let minCenterX = horizontalMargin + maxWidth / 2
    let maxCenterX = max(minCenterX, bounds.width - horizontalMargin - maxWidth / 2)
    let centerX = min(max(anchorRect.midX, minCenterX), maxCenterX)

    NSLayoutConstraint.activate([
      containerView.topAnchor.constraint(equalTo: topAnchor, constant: top),
      containerView.centerXAnchor.constraint(equalTo: leadingAnchor, constant: centerX),
      containerView.widthAnchor.constraint(lessThanOrEqualToConstant: maxWidth),
      containerView.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: horizontalMargin),
      containerView.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -horizontalMargin),
    ])
  }

  @objc func cancelTapped() {
    dismiss()
  }

  @objc func lowerFrequencyTapped() {
    guard onLowerFrequency() else {
      showFailure(message: "当前候选不能降频")
      return
    }
    dismiss()
  }

  @objc func deleteTapped() {
    guard onDelete() else {
      showFailure(message: "当前候选不能从词库删除")
      return
    }
    dismiss()
  }

  func showFailure(message: String) {
    titleLabel.text = "操作失败"
    messageLabel.text = message
    lowerFrequencyButton.isHidden = true
    deleteButton.isHidden = true
    cancelButton.setTitle("知道了", for: .normal)
  }

  func dismiss() {
    removeFromSuperview()
  }
}
