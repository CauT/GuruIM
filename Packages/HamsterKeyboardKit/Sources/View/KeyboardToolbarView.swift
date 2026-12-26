//
//  KeyboardToolbarView.swift
//
//
//  Created by morse on 2023/8/19.
//

import Combine
import HamsterKit
import HamsterUIKit
import UIKit

/**
 键盘工具栏

 用于显示：
 1. 候选文字，包含横向部分文字显示及下拉显示全部文字
 2. 常用功能视图
 */
class KeyboardToolbarView: NibLessView {
  private let appearance: KeyboardAppearance
  private let actionHandler: KeyboardActionHandler
  private let keyboardContext: KeyboardContext
  private var rimeContext: RimeContext
  private var style: CandidateBarStyle
  private var userInterfaceStyle: UIUserInterfaceStyle
  private var oldBounds: CGRect = .zero
  private var subscriptions = Set<AnyCancellable>()
  private var candidateBarConstraints = [NSLayoutConstraint]()

  /// Now Guru 按钮：打开 GURU 数据管理页面
  lazy var guruButton: UIButton = {
    let button = UIButton(type: .custom)
    button.translatesAutoresizingMaskIntoConstraints = false
    button.setImage(UIImage(systemName: "brain.head.profile"), for: .normal)
    button.setPreferredSymbolConfiguration(.init(font: .systemFont(ofSize: 18), scale: .default), forImageIn: .normal)
    button.tintColor = style.toolbarButtonFrontColor
    button.backgroundColor = style.toolbarButtonBackgroundColor
    button.addTarget(self, action: #selector(guruButtonTouchDownAction), for: .touchDown)
    button.addTarget(self, action: #selector(guruButtonTouchUpAction), for: .touchUpInside)
    button.addTarget(self, action: #selector(touchCancel), for: .touchCancel)
    button.addTarget(self, action: #selector(touchCancel), for: .touchUpOutside)
    return button
  }()

  /// Emoji 按钮：打开表情键盘
  lazy var emojiButton: UIButton = {
    let button = UIButton(type: .custom)
    button.translatesAutoresizingMaskIntoConstraints = false
    button.setImage(UIImage(systemName: "face.smiling"), for: .normal)
    button.setPreferredSymbolConfiguration(.init(font: .systemFont(ofSize: 18), scale: .default), forImageIn: .normal)
    button.tintColor = style.toolbarButtonFrontColor
    button.backgroundColor = style.toolbarButtonBackgroundColor
    button.addTarget(self, action: #selector(emojiButtonTouchDownAction), for: .touchDown)
    button.addTarget(self, action: #selector(emojiButtonTouchUpAction), for: .touchUpInside)
    button.addTarget(self, action: #selector(touchCancel), for: .touchCancel)
    button.addTarget(self, action: #selector(touchCancel), for: .touchUpOutside)
    return button
  }()

  /// 隐私开关按钮：点击切换「采集中 / 隐私暂停」状态
  lazy var privacyButton: UIButton = {
    let button = UIButton(type: .custom)
    button.translatesAutoresizingMaskIntoConstraints = false
    button.setPreferredSymbolConfiguration(.init(font: .systemFont(ofSize: 18), scale: .default), forImageIn: .normal)
    button.tintColor = style.toolbarButtonFrontColor
    button.backgroundColor = style.toolbarButtonBackgroundColor
    button.addTarget(self, action: #selector(privacyButtonTouchDownAction), for: .touchDown)
    button.addTarget(self, action: #selector(privacyButtonTouchUpAction), for: .touchUpInside)
    button.addTarget(self, action: #selector(touchCancel), for: .touchCancel)
    button.addTarget(self, action: #selector(touchCancel), for: .touchUpOutside)
    return button
  }()

  /// 解散键盘 Button
  lazy var dismissKeyboardButton: UIButton = {
    let button = UIButton(type: .custom)
    button.translatesAutoresizingMaskIntoConstraints = false
    button.setImage(UIImage(systemName: "chevron.down.circle"), for: .normal)
    button.setPreferredSymbolConfiguration(.init(font: .systemFont(ofSize: 18), scale: .default), forImageIn: .normal)
    button.tintColor = style.toolbarButtonFrontColor
    button.backgroundColor = style.toolbarButtonBackgroundColor
    button.addTarget(self, action: #selector(dismissKeyboardTouchDownAction), for: .touchDown)
    button.addTarget(self, action: #selector(dismissKeyboardTouchUpAction), for: .touchUpInside)
    button.addTarget(self, action: #selector(touchCancel), for: .touchCancel)
    button.addTarget(self, action: #selector(touchCancel), for: .touchUpOutside)
    return button
  }()

  // TODO: 常用功能栏
  lazy var commonFunctionBar: UIView = {
    let view = UIView(frame: .zero)
    view.translatesAutoresizingMaskIntoConstraints = false
    return view
  }()

  /// 剪贴板来源确认区域（仅在候选栏空闲态展示）
  lazy var clipboardConfirmView: UIView = {
    let view = UIView(frame: .zero)
    view.translatesAutoresizingMaskIntoConstraints = false
    view.isHidden = true
    return view
  }()

  lazy var clipboardConfirmLabel: UILabel = {
    let label = UILabel(frame: .zero)
    label.translatesAutoresizingMaskIntoConstraints = false
    label.font = .systemFont(ofSize: 12)
    label.textColor = .secondaryLabel
    label.numberOfLines = 1
    return label
  }()

  private var appOptionMap: [SourceAppMapping] = SourceAppMappingService.shared.mappings()

  private lazy var clipboardAppOptionButtons: [UIButton] = appOptionMap.map { item in
    let button = UIButton(type: .system)
    button.translatesAutoresizingMaskIntoConstraints = false
    button.setTitle(item.short, for: .normal)
    button.titleLabel?.font = .systemFont(ofSize: 12, weight: .semibold)
    button.backgroundColor = style.toolbarButtonBackgroundColor
    button.layer.cornerRadius = 6
    button.contentEdgeInsets = UIEdgeInsets(top: 3, left: 6, bottom: 3, right: 6)
    button.accessibilityIdentifier = "clipboard-app-\(item.short)"
    button.addTarget(self, action: #selector(clipboardAppOptionTapped(_:)), for: .touchUpInside)
    return button
  }

  lazy var clipboardAppOptionsStackView: UIStackView = {
    let stack = UIStackView(arrangedSubviews: clipboardAppOptionButtons)
    stack.translatesAutoresizingMaskIntoConstraints = false
    stack.axis = .horizontal
    stack.alignment = .center
    stack.distribution = .fillProportionally
    stack.spacing = 4
    return stack
  }()

  lazy var clipboardConfirmCloseButton: UIButton = {
    let button = UIButton(type: .system)
    button.translatesAutoresizingMaskIntoConstraints = false
    button.setTitle("关闭", for: .normal)
    button.titleLabel?.font = .systemFont(ofSize: 12, weight: .semibold)
    button.addTarget(self, action: #selector(clipboardConfirmCloseTapped), for: .touchUpInside)
    return button
  }()

  /// 候选文字视图
  lazy var candidateBarView: CandidateBarView = {
    let view = CandidateBarView(
      style: style,
      actionHandler: actionHandler,
      keyboardContext: keyboardContext,
      rimeContext: rimeContext
    )
    return view
  }()

  init(appearance: KeyboardAppearance, actionHandler: KeyboardActionHandler, keyboardContext: KeyboardContext, rimeContext: RimeContext) {
    self.appearance = appearance
    self.actionHandler = actionHandler
    self.keyboardContext = keyboardContext
    self.rimeContext = rimeContext
    // KeyboardToolbarView 为 candidateBarStyle 样式根节点, 这里生成一次，减少计算次数
    self.style = appearance.candidateBarStyle
    self.userInterfaceStyle = keyboardContext.colorScheme

    super.init(frame: .zero)

    setupSubview()

    combine()
  }

  func setupSubview() {
    constructViewHierarchy()
    activateViewConstraints()
    setupAppearance()
  }

  override func layoutSubviews() {
    super.layoutSubviews()

    if userInterfaceStyle != keyboardContext.colorScheme {
      userInterfaceStyle = keyboardContext.colorScheme
      setupAppearance()
      candidateBarView.setStyle(self.style)
    }
  }

  override func constructViewHierarchy() {
    addSubview(commonFunctionBar)
    addSubview(clipboardConfirmView)
    clipboardConfirmView.addSubview(clipboardConfirmLabel)
    clipboardConfirmView.addSubview(clipboardAppOptionsStackView)
    clipboardConfirmView.addSubview(clipboardConfirmCloseButton)
    commonFunctionBar.addSubview(guruButton)
    commonFunctionBar.addSubview(emojiButton)
    commonFunctionBar.addSubview(privacyButton)
    if keyboardContext.displayKeyboardDismissButton {
      commonFunctionBar.addSubview(dismissKeyboardButton)
    }
    updatePrivacyButtonAppearance()
  }

  override func activateViewConstraints() {
    var constraints: [NSLayoutConstraint] = [
      commonFunctionBar.topAnchor.constraint(equalTo: topAnchor),
      commonFunctionBar.bottomAnchor.constraint(equalTo: bottomAnchor),
      commonFunctionBar.leadingAnchor.constraint(equalTo: leadingAnchor),
      commonFunctionBar.trailingAnchor.constraint(equalTo: trailingAnchor),
      clipboardConfirmView.topAnchor.constraint(equalTo: topAnchor),
      clipboardConfirmView.bottomAnchor.constraint(equalTo: bottomAnchor),
      clipboardConfirmView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
      clipboardConfirmView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
    ]

    // Guru button: 居中显示
    constraints.append(contentsOf: [
      guruButton.centerXAnchor.constraint(equalTo: commonFunctionBar.centerXAnchor),
      guruButton.centerYAnchor.constraint(equalTo: commonFunctionBar.centerYAnchor),
      guruButton.heightAnchor.constraint(equalTo: commonFunctionBar.heightAnchor, multiplier: 0.8),
      guruButton.widthAnchor.constraint(equalTo: guruButton.heightAnchor),
    ])

    // Emoji 按钮：位于隐私按钮左侧
    constraints.append(contentsOf: [
      emojiButton.heightAnchor.constraint(equalTo: commonFunctionBar.heightAnchor, multiplier: 0.8),
      emojiButton.widthAnchor.constraint(equalTo: emojiButton.heightAnchor),
      emojiButton.centerYAnchor.constraint(equalTo: commonFunctionBar.centerYAnchor),
    ])

    // 隐私按钮：紧靠 emoji 按钮右侧
    constraints.append(contentsOf: [
      privacyButton.heightAnchor.constraint(equalTo: commonFunctionBar.heightAnchor, multiplier: 0.8),
      privacyButton.widthAnchor.constraint(equalTo: privacyButton.heightAnchor),
      privacyButton.centerYAnchor.constraint(equalTo: commonFunctionBar.centerYAnchor),
      privacyButton.leadingAnchor.constraint(equalTo: emojiButton.trailingAnchor, constant: 4),
    ])
    if keyboardContext.displayKeyboardDismissButton {
      constraints.append(contentsOf: [
        dismissKeyboardButton.heightAnchor.constraint(equalTo: dismissKeyboardButton.widthAnchor),
        dismissKeyboardButton.trailingAnchor.constraint(equalTo: commonFunctionBar.trailingAnchor),
        dismissKeyboardButton.topAnchor.constraint(lessThanOrEqualTo: commonFunctionBar.topAnchor),
        commonFunctionBar.bottomAnchor.constraint(greaterThanOrEqualTo: dismissKeyboardButton.bottomAnchor),
        dismissKeyboardButton.centerYAnchor.constraint(equalTo: commonFunctionBar.centerYAnchor),
        privacyButton.trailingAnchor.constraint(equalTo: dismissKeyboardButton.leadingAnchor, constant: -4),
      ])
    } else {
      constraints.append(
        privacyButton.trailingAnchor.constraint(equalTo: commonFunctionBar.trailingAnchor)
      )
    }

    NSLayoutConstraint.activate(constraints)

    NSLayoutConstraint.activate([
      clipboardConfirmLabel.leadingAnchor.constraint(equalTo: clipboardConfirmView.leadingAnchor),
      clipboardConfirmLabel.centerYAnchor.constraint(equalTo: clipboardConfirmView.centerYAnchor),
      clipboardConfirmCloseButton.trailingAnchor.constraint(equalTo: clipboardConfirmView.trailingAnchor),
      clipboardConfirmCloseButton.centerYAnchor.constraint(equalTo: clipboardConfirmView.centerYAnchor),
      clipboardAppOptionsStackView.leadingAnchor.constraint(greaterThanOrEqualTo: clipboardConfirmLabel.trailingAnchor, constant: 8),
      clipboardAppOptionsStackView.trailingAnchor.constraint(equalTo: clipboardConfirmCloseButton.leadingAnchor, constant: -8),
      clipboardAppOptionsStackView.centerYAnchor.constraint(equalTo: clipboardConfirmView.centerYAnchor),
    ])
  }

  override func setupAppearance() {
    self.style = appearance.candidateBarStyle
    guruButton.tintColor = style.toolbarButtonFrontColor
    emojiButton.tintColor = style.toolbarButtonFrontColor
    if keyboardContext.displayKeyboardDismissButton {
      dismissKeyboardButton.tintColor = style.toolbarButtonFrontColor
    }
    updatePrivacyButtonAppearance()
  }

  func updatePrivacyButtonAppearance() {
    let collecting = GURUPrivacyService.shared.isCollectionEnabled
    let icon = collecting ? "eye" : "eye.slash"
    privacyButton.setImage(UIImage(systemName: icon), for: .normal)
    privacyButton.tintColor = collecting ? style.toolbarButtonFrontColor : .systemOrange
  }

  func updateCandidatePhoneticLabel(with userInput: String) {
    guard !keyboardContext.enableEmbeddedInputMode else { return }

    if keyboardContext.keyboardType.isChineseNineGrid {
      candidateBarView.phoneticLabel.text = rimeContext.t9UserInputKey
    } else {
      candidateBarView.phoneticLabel.text = userInput
    }
  }

  func combine() {
    rimeContext.userInputKeyPublished
      .receive(on: DispatchQueue.main)
      .sink { [weak self] in
        guard let self = self else { return }
        let isEmpty = $0.isEmpty
        if !isEmpty {
          self.dismissClipboardSourcePromptForTyping()
        }
        // 有联想候选时，即使 userInputKey 为空也要保持候选栏可见
        let hasAssociations = !self.rimeContext.suggestions.isEmpty
        self.commonFunctionBar.isHidden = !isEmpty || hasAssociations
        self.candidateBarView.isHidden = isEmpty && !hasAssociations
        self.updateClipboardConfirmVisibility()

        self.installCandidateBarIfNeeded()

        self.updateCandidatePhoneticLabel(with: $0)
      }
      .store(in: &subscriptions)

    // 联想候选清空时（如用户删除文字），恢复工具栏显示
    rimeContext.$suggestions
      .receive(on: DispatchQueue.main)
      .sink { [weak self] suggestions in
        guard let self = self else { return }
        guard self.rimeContext.userInputKey.isEmpty else { return }
        let hasAssociations = !suggestions.isEmpty
        self.commonFunctionBar.isHidden = hasAssociations
        self.candidateBarView.isHidden = !hasAssociations
        self.updateClipboardConfirmVisibility()
        self.installCandidateBarIfNeeded()
      }
      .store(in: &subscriptions)

    keyboardContext.$clipboardSourceAppPrompt
      .receive(on: DispatchQueue.main)
      .sink { [weak self] _ in
        self?.updateClipboardConfirmVisibility()
      }
      .store(in: &subscriptions)

    keyboardContext.$shouldShowClipboardSourceConfirmPrompt
      .receive(on: DispatchQueue.main)
      .sink { [weak self] _ in
        self?.updateClipboardConfirmVisibility()
      }
      .store(in: &subscriptions)

    keyboardContext.$defaultClipboardSourceApp
      .receive(on: DispatchQueue.main)
      .sink { [weak self] _ in
        self?.updateClipboardConfirmVisibility()
      }
      .store(in: &subscriptions)

    keyboardContext.$isClipboardSourceEditorVisible
      .receive(on: DispatchQueue.main)
      .sink { [weak self] _ in
        self?.updateClipboardConfirmVisibility()
      }
      .store(in: &subscriptions)

  }

  func updateClipboardConfirmVisibility() {
    let shouldShowAutoPrompt = rimeContext.userInputKey.isEmpty &&
      rimeContext.suggestions.isEmpty &&
      keyboardContext.shouldShowClipboardSourceConfirmPrompt
    let shouldShow = keyboardContext.isClipboardSourceEditorVisible || shouldShowAutoPrompt

    clipboardConfirmView.isHidden = !shouldShow
    if shouldShow {
      let defaultApp = keyboardContext.defaultClipboardSourceApp ?? "未知"
      if let app = keyboardContext.clipboardSourceAppPrompt, !app.isEmpty {
        clipboardConfirmLabel.text = "来源:\(app) 上次默认:\(defaultApp)"
      } else {
        clipboardConfirmLabel.text = "上次默认:\(defaultApp)"
      }
      candidateBarView.isHidden = true
      commonFunctionBar.isHidden = true
    } else {
      let hasCandidateContent = !rimeContext.userInputKey.isEmpty || !rimeContext.suggestions.isEmpty
      candidateBarView.isHidden = !hasCandidateContent
      commonFunctionBar.isHidden = hasCandidateContent
    }
  }

  private func installCandidateBarIfNeeded() {
    guard candidateBarView.superview == nil else { return }
    candidateBarView.translatesAutoresizingMaskIntoConstraints = false
    candidateBarView.setStyle(style)
    addSubview(candidateBarView)

    let constraints = [
      candidateBarView.topAnchor.constraint(equalTo: topAnchor),
      candidateBarView.bottomAnchor.constraint(equalTo: bottomAnchor),
      candidateBarView.trailingAnchor.constraint(equalTo: trailingAnchor),
      candidateBarView.leadingAnchor.constraint(equalTo: leadingAnchor),
    ]

    candidateBarConstraints = constraints
    NSLayoutConstraint.activate(candidateBarConstraints)
  }

  private func dismissClipboardSourcePromptForTyping() {
    guard keyboardContext.isClipboardSourceEditorVisible ||
          keyboardContext.shouldShowClipboardSourceConfirmPrompt else { return }
    keyboardContext.isClipboardSourceEditorVisible = false
    keyboardContext.shouldShowClipboardSourceConfirmPrompt = false
    keyboardContext.didDismissClipboardSourcePromptInSession = true
  }

  @objc func clipboardAppOptionTapped(_ sender: UIButton) {
    guard let short = sender.title(for: .normal),
          let selected = appOptionMap.first(where: { $0.short == short })?.full else { return }
    keyboardContext.confirmedClipboardSourceApp = selected
    keyboardContext.defaultClipboardSourceApp = selected
    UserDefaults(suiteName: HamsterConstants.appGroupName)?
      .set(selected, forKey: HamsterConstants.guruLastSelectedSourceAppKey)
    keyboardContext.isClipboardSourceEditorVisible = false
    keyboardContext.clipboardSourceAppPrompt = nil
    keyboardContext.shouldShowClipboardSourceConfirmPrompt = false
    keyboardContext.didDismissClipboardSourcePromptInSession = true
    ClipboardSourceAppService.shared.consumePendingSourceAppName()
    updateClipboardConfirmVisibility()
  }

  @objc func clipboardConfirmCloseTapped() {
    keyboardContext.isClipboardSourceEditorVisible = false
    keyboardContext.clipboardSourceAppPrompt = nil
    keyboardContext.shouldShowClipboardSourceConfirmPrompt = false
    keyboardContext.didDismissClipboardSourcePromptInSession = true
    ClipboardSourceAppService.shared.consumePendingSourceAppName()
    updateClipboardConfirmVisibility()
  }

  @objc func dismissKeyboardTouchDownAction() {
    dismissKeyboardButton.backgroundColor = style.toolbarButtonPressedBackgroundColor
  }

  @objc func dismissKeyboardTouchUpAction() {
    dismissKeyboardButton.backgroundColor = style.toolbarButtonBackgroundColor
    actionHandler.handle(.release, on: .dismissKeyboard)
  }

  @objc func guruButtonTouchDownAction() {
    guruButton.backgroundColor = style.toolbarButtonPressedBackgroundColor
  }

  @objc func guruButtonTouchUpAction() {
    guruButton.backgroundColor = style.toolbarButtonBackgroundColor
    actionHandler.handle(.release, on: .url(URL(string: "hamster://com.desgemini.guru/guru"), id: "openGuru"))
  }

  @objc func emojiButtonTouchDownAction() {
    emojiButton.backgroundColor = style.toolbarButtonPressedBackgroundColor
  }

  @objc func emojiButtonTouchUpAction() {
    emojiButton.backgroundColor = style.toolbarButtonBackgroundColor
    keyboardContext.setKeyboardType(.emojis)
  }

  @objc func privacyButtonTouchDownAction() {
    privacyButton.backgroundColor = style.toolbarButtonPressedBackgroundColor
  }

  @objc func privacyButtonTouchUpAction() {
    privacyButton.backgroundColor = style.toolbarButtonBackgroundColor
    GURUPrivacyService.shared.toggle()
    updatePrivacyButtonAppearance()
  }

  @objc func touchCancel() {
    dismissKeyboardButton.backgroundColor = style.toolbarButtonBackgroundColor
    guruButton.backgroundColor = style.toolbarButtonBackgroundColor
    emojiButton.backgroundColor = style.toolbarButtonBackgroundColor
    privacyButton.backgroundColor = style.toolbarButtonBackgroundColor
  }
}
