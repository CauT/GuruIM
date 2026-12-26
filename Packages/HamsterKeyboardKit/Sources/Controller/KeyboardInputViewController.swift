//
//  KeyboardViewController.swift
//  KeyboardKit
//
//  Created by Daniel Saidi on 2018-03-13.
//  Copyright © 2018-2023 Daniel Saidi. All rights reserved.
//

import Combine
import HamsterKit
import ObjectiveC.runtime
import OSLog
import UIKit

enum EnglishSuggestionPolicy {
  static let completionCandidateIndex = -3
  static let codeSnippetCandidateIndex = -4
  static let maximumCompletionCandidateCount = 1
  static let completionCandidateInsertionIndex = 2

  private static let asciiEnglishCharacters = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ'")

  static func isEnabled(for keyboardType: KeyboardType, allowChineseKeyboard: Bool = false) -> Bool {
    if keyboardType.isAlphabetic { return true }
    guard allowChineseKeyboard else { return false }
    return keyboardType.isChinesePrimaryKeyboard || keyboardType.isChineseNineGrid
  }

  static func isGeneratedEnglishSuggestion(_ suggestion: CandidateSuggestion) -> Bool {
    suggestion.index == completionCandidateIndex || suggestion.index == codeSnippetCandidateIndex
  }

  static func insertCompletionCandidates(
    _ completionCandidates: [CandidateSuggestion],
    into baseCandidates: [CandidateSuggestion]
  ) -> [CandidateSuggestion] {
    guard
      var completion = completionCandidates.first,
      baseCandidates.count >= completionCandidateInsertionIndex
    else { return baseCandidates }

    var result = baseCandidates
    let insertionIndex = completionCandidateInsertionIndex
    completion.label = "\(insertionIndex + 1)"
    completion.isAutocomplete = result.isEmpty
    result.insert(completion, at: insertionIndex)
    return result
  }

  static func removingEnglishCandidates(
    from candidates: [CandidateSuggestion],
    matching typedWord: String
  ) -> [CandidateSuggestion] {
    candidates.filter { !isEnglishCandidate($0, matching: typedWord) }
  }

  static func isEnglishCandidate(_ suggestion: CandidateSuggestion, matching typedWord: String) -> Bool {
    guard
      let typed = normalizedEnglishToken(typedWord),
      let candidate = normalizedEnglishToken(suggestion.text)
    else { return false }
    return candidate == typed || candidate.hasPrefix(typed)
  }

  private static func normalizedEnglishToken(_ text: String) -> String? {
    let normalized = text
      .replacingOccurrences(of: "’", with: "'")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    guard !normalized.isEmpty else { return nil }
    guard normalized.unicodeScalars.allSatisfy({ asciiEnglishCharacters.contains($0) }) else { return nil }
    return normalized.lowercased()
  }
}

/**
 This class extends `UIInputViewController` with KeyboardKit
 specific functionality.

 该类扩展了 `UIInputViewController` 的 KeyboardKit 特定功能。

 When you use KeyboardKit, simply inherit this class instead
 of `UIInputViewController` to extend your controller with a
 set of additional lifecycle functions, properties, services
 etc. such as ``viewWillSetupKeyboard()``, ``keyboardContext``
 and ``keyboardActionHandler``.

 当您使用 KeyboardKit 时，只需继承该类而非 `UIInputViewController` 类，
 即可使用一组附加的生命周期函数、属性、服务等来扩展您的控制器，
 例如 `viewWillSetupKeyboard()``、`keyboardContext`` 和 `keyboardActionHandler``。

 You may notice that KeyboardKit's own views use initializer
 parameters instead of environment objects. It's intentional,
 to better communicate the dependencies of each view.

 您可能会注意到，KeyboardKit 自己的视图使用初始化器参数而非环境对象。这是有意为之，以便更好地传达每个视图的依赖关系。
 */
open class KeyboardInputViewController: UIInputViewController, KeyboardController, UIInputViewAudioFeedback {
  // MARK: - Clipboard Polling

  open var enableInputClicksWhenVisible: Bool { true }

  /// 键盘显示期间的剪贴板轮询 timer，每 2 秒检查一次 changeCount
  /// 只轮询 changeCount（整数），不读取内容，不触发隐私 banner；内容仅在 changeCount 变化时读取一次
  private var clipboardTimer: Timer?
  private var clipboardStartupWorkItem: DispatchWorkItem?
  private var keyboardRootView: KeyboardRootView?
  private var keyboardRootConstraints = [NSLayoutConstraint]()
  private var didConfigureRIMEHandlers = false
  private var isRIMEStartupScheduled = false
  private var isKeyboardViewVisible = false

  // MARK: - View Controller Lifecycle ViewController 生命周期

  override open func viewDidLoad() {
    super.viewDidLoad()
    // setupInitialWidth()
    // setupLocaleObservation()
    // setupNextKeyboardBehavior()
    // KeyboardUrlOpener.shared.controller = self
    setupCombineRIMEInput()
  }

  override open func viewWillAppear(_ animated: Bool) {
    super.viewWillAppear(animated)
    isKeyboardViewVisible = true
    resetTransientKeyboardPresentationState()
    viewWillSetupKeyboard()
    viewWillSyncWithContext()
    setupRIME()
    // GURU: 每次键盘弹出开启新 session（隐私模式下跳过）
    if GURUPrivacyService.shared.isCollectionEnabled {
      guruBeginSession()
      scheduleDeferredStartupCollectionWork()
    }

    // fix: 屏幕边缘按键触摸延迟
    // https://stackoverflow.com/questions/39813245/touchesbeganwithevent-is-delayed-at-left-edge-of-screen
    // 注意：添加代码日志中会有警告
    // [Warning] Trying to set delaysTouchesBegan to NO on a system gate gesture recognizer - this is unsupported and will have undesired side effects
    // 如果后续有更好的解决方案，可以替换此方案
    view.window?.gestureRecognizers?.forEach {
      $0.delaysTouchesBegan = false
    }

  }

  override open func viewWillDisappear(_ animated: Bool) {
    super.viewWillDisappear(animated)
    isKeyboardViewVisible = false
    clipboardStartupWorkItem?.cancel()
    clipboardStartupWorkItem = nil
    clipboardTimer?.invalidate()
    clipboardTimer = nil
    textContextSyncWorkItem?.cancel()
    textContextSyncWorkItem = nil
    resetTransientKeyboardPresentationState()
    // GURU: 键盘收起时保存本次 session
    guruFinalizeSession()
    shutdownRIME()
  }

  override open func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    // Logger.statistics.debug("KeyboardInputViewController: viewDidLayoutSubviews()")
    keyboardContext.syncAfterLayout(with: self)
  }

  override open func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
    // Logger.statistics.info("controller traitCollectionDidChange()")
    super.traitCollectionDidChange(previousTraitCollection)
    viewWillSyncWithContext()
  }

  /// 内存回收
//  override open func didReceiveMemoryWarning() {
//    shutdownRIME()
//    setupRIME()
//  }

  // MARK: - Keyboard View Controller Lifecycle

  /**
   This function is called whenever the keyboard view must
   be created or updated.

   每当必须创建或更新键盘视图时，都会调用该函数。

   This will by default set up a ``KeyboardRootView`` as the
   main view, but you can override it to use a custom view.

   默认情况下，这将设置一个 "KeyboardRootView"（系统键盘）作为主视图，但你可以覆盖它以使用自定义视图。
   */

  open func viewWillSetupKeyboard() {
    if let keyboardRootView {
      if keyboardRootView.superview !== view {
        view.addSubview(keyboardRootView)
        NSLayoutConstraint.activate(keyboardRootConstraints)
      }
      keyboardRootView.restoreCollapsedCandidateLayoutIfNeeded()
      return
    }

    let keyboardRootView = KeyboardRootView(
      keyboardLayoutProvider: keyboardLayoutProvider,
      appearance: keyboardAppearance,
      actionHandler: keyboardActionHandler,
      keyboardContext: keyboardContext,
      calloutContext: calloutContext,
      rimeContext: rimeContext
    )

    // 设置键盘的View
    keyboardRootView.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(keyboardRootView)
    let constraints = [
      keyboardRootView.topAnchor.constraint(equalTo: view.topAnchor),
      keyboardRootView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
      keyboardRootView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      keyboardRootView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
    ]
    NSLayoutConstraint.activate(constraints)
    self.keyboardRootView = keyboardRootView
    self.keyboardRootConstraints = constraints
    keyboardRootView.restoreCollapsedCandidateLayoutIfNeeded()
  }

  deinit {
    view.subviews.forEach { $0.removeFromSuperview() }
  }

  /**
   This function is called whenever the controller must be
   synced with its ``keyboardContext``.

   每当 controller 必须与其 ``keyboardContext`` 同步时，就会调用此函数。

   This will by default sync with keyboard contexts if the
   ``isContextSyncEnabled`` is `true`. You can override it
   to customize syncing or sync with more contexts.

   如果 ``isContextSyncEnabled`` 为 `true`，默认情况下将与 KeyboardContext 同步。
   你可以覆盖它以自定义同步或与更多上下文同步。
   */
  open func viewWillSyncWithContext() {
    keyboardContext.sync(with: self)
    keyboardTextContext.sync(with: self)
  }

  // MARK: - Combine

  var cancellables = Set<AnyCancellable>()

  // MARK: - Properties

  /**
   The original text document proxy that was used to start
   the keyboard extension.

   用于启动键盘扩展程序的原生文本文档代理。

   This stays the same even if a ``textInputProxy`` is set,
   which makes ``textDocumentProxy`` return the custom one
   instead of the original one.

   即使设置了 ``textInputProxy`` 也不会改变，这将使 ``textDocumentProxy`` 返回自定义的文档，而不是原始文档。
   */
  open var mainTextDocumentProxy: UITextDocumentProxy {
    super.textDocumentProxy
  }

  /**
   The text document proxy to use, which can either be the
   original text input proxy or the ``textInputProxy``, if
   it is set to a custom value.

   要使用的 document proxy，可以是原生的文本输入代理，也可以是 ``textInputProxy``（如果设置为自定义值）。
   */
  override open var textDocumentProxy: UITextDocumentProxy {
//    textInputProxy ?? mainTextDocumentProxy
    mainTextDocumentProxy
  }

  /**
   A custom text input proxy to which text can be routed.

   自定义文本输入代理，可将文本传送到该代理。

   Setting the property makes ``textDocumentProxy`` return
   the custom proxy instead of the original one.

   设置该属性可使 ``textDocumentProxy`` 返回自定义代理，而不是原始代理。
   */
//  public var textInputProxy: TextInputProxy? {
//    didSet { viewWillSyncWithContext() }
//  }

  // MARK: - Observables

  /**
   The default, observable autocomplete context.

   默认的、可观察的自动完成上下文。

   This context is used as global state for the keyboard's
   autocomplete, e.g. the current suggestions.

   该上下文用作键盘自动完成的全局状态，例如当前建议。
   */
  public lazy var autocompleteContext = AutocompleteContext()

  /**
   The default, observable callout context.

   默认的可观察呼出上下文。

   This is used as global state for the callouts that show
   the currently typed character.

   这将作为显示当前键入字符的呼出的全局状态。
   */
  public lazy var calloutContext = KeyboardCalloutContext(
    action: ActionCalloutContext(
      actionHandler: keyboardActionHandler,
      actionProvider: calloutActionProvider
    ),
    input: InputCalloutContext(
      isEnabled: UIDevice.current.userInterfaceIdiom == .phone)
  )

  /**
   The default, observable keyboard context.

   默认的, 可观察键盘上下文。

   This is used as global state for the keyboard's overall
   state and configuration like locale, device, screen etc.

   这是键盘整体状态和配置（如本地、设备、屏幕等）的全局状态。
   */
  public lazy var keyboardContext = KeyboardContext(controller: self)

  /**
   The default, observable feedback settings.

   默认的，可观察的反馈设置。

   This property is used as a global configuration for the
   keyboard's feedback, e.g. audio and haptic feedback.

   该属性用作键盘反馈（如音频和触觉反馈）的全局配置。
   */
  public lazy var keyboardFeedbackSettings: KeyboardFeedbackSettings = {
    let enableAudio = keyboardContext.hamsterConfiguration?.keyboard?.enableKeySounds ?? false
    let enableHaptic = keyboardContext.hamsterConfiguration?.keyboard?.enableHapticFeedback ?? false
    let hapticFeedbackIntensity = keyboardContext.hamsterConfiguration?.keyboard?.hapticFeedbackIntensity ?? 2
    let hapticFeedback = HapticIntensity(rawValue: hapticFeedbackIntensity)?.hapticFeedback() ?? .mediumImpact
    return KeyboardFeedbackSettings(
      audioConfiguration: enableAudio ? .enabled : .noFeedback,
      hapticConfiguration: enableHaptic ? .init(
        tap: hapticFeedback,
        doubleTap: hapticFeedback,
        longPress: hapticFeedback,
        longPressOnSpace: hapticFeedback,
        repeat: .selectionChanged
      ) : .noFeedback
    )
  }()

  /**
   The default, observable keyboard text context.

   默认的、可观察到的键盘文本上下文。

   This is used as global state to let you observe text in
   the ``textDocumentProxy``.

   这将作为全局状态，让您观察 ``textDocumentProxy`` 中的文本。
   */
  public lazy var keyboardTextContext = KeyboardTextContext()

  // MARK: - Services

  /**
   The autocomplete provider that is used to provide users
   with autocomplete suggestions.

   用于向用户提供自动完成建议的自动完成 provider。

   You can replace this with a custom implementation.

   您可以用自定义实现来替代它。
   */
  public lazy var autocompleteProvider: AutocompleteProvider = DisabledAutocompleteProvider()

  /**
   The callout action provider that is used to provide the
   keyboard with secondary callout actions.

   用于为键盘提供辅助呼出操作的呼出操作 provider。

   You can replace this with a custom implementation.

   您可以用自定义实现来替代它。
   */
  public lazy var calloutActionProvider: CalloutActionProvider = StandardCalloutActionProvider(
    keyboardContext: keyboardContext
  ) {
    didSet { refreshProperties() }
  }

  /**
   The input set provider that is used to define the input
   keys of the keyboard.

   输入集提供程序，用于定义键盘的输入键。

   You can replace this with a custom implementation.

   您可以用自定义实现来替代它。
   */
  public lazy var inputSetProvider: InputSetProvider = StandardInputSetProvider(
    keyboardContext: keyboardContext
  ) {
    didSet { refreshProperties() }
  }

  /**
   The action handler that will be used by the keyboard to
   handle keyboard actions.

   用于处理按键 action 的 action 处理程序。

   You can replace this with a custom implementation.

   您可以用自定义实现来替代它。
   */
  public lazy var keyboardActionHandler: KeyboardActionHandler = StandardKeyboardActionHandler(
    controller: self,
    keyboardContext: keyboardContext,
    rimeContext: rimeContext,
    keyboardBehavior: keyboardBehavior,
    autocompleteContext: autocompleteContext,
    keyboardFeedbackHandler: keyboardFeedbackHandler,
    spaceDragGestureHandler: SpaceCursorDragGestureHandler(
      feedbackHandler: keyboardFeedbackHandler,
      sensitivity: .custom(points: keyboardContext.hamsterConfiguration?.swipe?.spaceDragSensitivity ?? 5),
      action: { [weak self] in
        guard let self = self else { return }
        let offset = self.textDocumentProxy.spaceDragOffset(for: $0)
        self.adjustTextPosition(byCharacterOffset: offset ?? $0)
      }
    )
  ) {
    didSet { refreshProperties() }
  }

  /**
   The appearance that is used to customize the keyboard's
   design, such as its colors, fonts etc.

   用于自定义键盘的外观，如颜色、字体等。

   You can replace this with a custom implementation.

   您可以用自定义实现来替代它。
   */
  public lazy var keyboardAppearance: KeyboardAppearance = StandardKeyboardAppearance(keyboardContext: keyboardContext)

  /**
   The behavior that is used to determine how the keyboard
   should behave when certain things happen.

   用于确定在某些事情发生时键盘应表现的行为。

   You can replace this with a custom implementation.

   您可以用自定义实现来替代它。
   */
  public lazy var keyboardBehavior: KeyboardBehavior = StandardKeyboardBehavior(keyboardContext: keyboardContext)

  /**
   The feedback handler that is used to trigger haptic and
   audio feedback.

   用于触发触觉和音频反馈的反馈处理程序。

   You can replace this with a custom implementation.

   您可以用自定义实现来替代它。
   */
  public lazy var keyboardFeedbackHandler: KeyboardFeedbackHandler = StandardKeyboardFeedbackHandler(settings: keyboardFeedbackSettings)

  /**
   This keyboard layout provider that is used to setup the
   complete set of keys and their layout.

   此键盘布局 provider 用于设置整套键盘按键及其布局。

   You can replace this with a custom implementation.

   您可以用自定义实现来替代它。
   */
  public lazy var keyboardLayoutProvider: KeyboardLayoutProvider = StandardKeyboardLayoutProvider(
    keyboardContext: keyboardContext,
    inputSetProvider: inputSetProvider
  )

  /**
   RIME 引擎上下文
   */
  public lazy var rimeContext = RimeContext()

  // MARK: - Text And Selection, Implementations UITextInputDelegate

  /// 当文档中的选择即将发生变化时，通知输入委托。
  override open func selectionWillChange(_ textInput: UITextInput?) {
    super.selectionWillChange(textInput)
    resetAutocomplete()
  }

  /// 当文档中的选择发生变化时，通知输入委托。
  override open func selectionDidChange(_ textInput: UITextInput?) {
    super.selectionDidChange(textInput)
    resetAutocomplete()
  }

  /// 当 Document 中的 text 即将发生变化时，通知输入委托。
  /// - parameters:
  ///   * textInput: 采用 UITextInput 协议的文档实例。
  override open func textWillChange(_ textInput: UITextInput?) {
    super.textWillChange(textInput)

    // fix: 键盘跟随环境显示数字键盘
    if let keyboardType = textDocumentProxy.keyboardType, keyboardType.isNumberType {
      keyboardContext.setKeyboardType(.numericNineGrid)
    }
    applyAutomaticLanguageSwitchIfNeeded()

    if keyboardContext.textDocumentProxy === textDocumentProxy { return }
    keyboardContext.textDocumentProxy = textDocumentProxy
  }

  /// 当 Document 中的 text 发生变化时，通知输入委托。
  /// - parameters:
  ///   * textInput: 采用 UITextInput 协议的文档实例。
  override open func textDidChange(_ textInput: UITextInput?) {
    super.textDidChange(textInput)
//    performAutocomplete()
//    performTextContextSync()
//    tryChangeToPreferredKeyboardTypeAfterTextDidChange()

    // fix: 输出栏点击右侧x形按钮后, 输入法候选栏内容没有跟随输入栏一同清空
    // 注意：有联想候选时不 reset，避免上屏后 setMarkedText("") 引发的时序问题清掉候选词
    if !self.textDocumentProxy.hasText && self.rimeContext.suggestions.isEmpty {
      self.rimeContext.reset()
    }
  }

  // MARK: - English Autocomplete

  /// 英文模式下利用 UITextChecker 生成系统词库候选，更新 rimeContext.suggestions
  @MainActor
  private func updateEnglishSuggestions() {
    guard EnglishSuggestionPolicy.isEnabled(
      for: keyboardContext.keyboardType,
      allowChineseKeyboard: keyboardContext.enableEnglishSuggestionsOnChineseKeyboard
    ) else {
      clearEnglishSuggestions()
      return
    }

    // 取光标前最后一个单词（空格/换行分隔）
    let before = textDocumentProxy.documentContextBeforeInput ?? ""
    let word = before.components(separatedBy: .whitespacesAndNewlines).last ?? ""
    let quickTextCandidates = quickTextSuggestions(for: word)
    let isEnglishWord = word.allSatisfy({ $0.isLetter || $0 == "'" })
    guard !word.isEmpty, isEnglishWord || !quickTextCandidates.isEmpty else {
      // 不是字母组合时清空英文候选
      clearEnglishSuggestions()
      return
    }

    var existingBaseCandidates = rimeContext.suggestions.filter {
      !EnglishSuggestionPolicy.isGeneratedEnglishSuggestion($0) &&
        $0.index != QuickTextStore.candidateIndex
    }
    if isEnglishWord {
      existingBaseCandidates = EnglishSuggestionPolicy.removingEnglishCandidates(
        from: existingBaseCandidates,
        matching: word
      )
    }
    let existingTexts = Set(existingBaseCandidates.map(\.text))
    var candidatePool: [CandidateSuggestion] = quickTextCandidates.filter {
      !existingTexts.contains($0.text)
    } + existingBaseCandidates
    var completionCandidates = [CandidateSuggestion]()
    if isEnglishWord {
      let checker = UITextChecker()
      let nsWord = word as NSString
      let range = NSRange(location: 0, length: nsWord.length)
      var completions = checker.completions(forPartialWordRange: range, in: word, language: "en_US") ?? []
      completions = EnglishWordFrequencyStore.shared.reorder(candidates: completions, typedWord: word)

      completionCandidates = completions.prefix(EnglishSuggestionPolicy.maximumCompletionCandidateCount).enumerated().map { i, completion in
        CandidateSuggestion(
          index: EnglishSuggestionPolicy.completionCandidateIndex,
          label: "\(i + 1)",
          text: completion,
          title: completion,
          isAutocomplete: false,
          subtitle: nil
        )
      }
    }

    // 代码场景下提供轻量片段候选
    if isLikelyCodeInputContext(), let snippet = codeSnippet(for: word) {
      candidatePool.insert(
        CandidateSuggestion(
          index: EnglishSuggestionPolicy.codeSnippetCandidateIndex,
          label: "S",
          text: snippet,
          title: snippet.replacingOccurrences(of: "\n", with: "↩︎"),
          isAutocomplete: candidatePool.isEmpty,
          subtitle: "Snippet"
        ),
        at: 0
      )
    }
    // 记录当前单词长度，选中候选时用于删除已输入的部分词
    rimeContext.calcExpressionLength = word.count
    rimeContext.suggestions = EnglishSuggestionPolicy.insertCompletionCandidates(
      completionCandidates,
      into: candidatePool
    )
  }

  private func clearEnglishSuggestions() {
    guard rimeContext.suggestions.contains(where: EnglishSuggestionPolicy.isGeneratedEnglishSuggestion) else { return }
    rimeContext.suggestions.removeAll(where: EnglishSuggestionPolicy.isGeneratedEnglishSuggestion)
  }

  private func quickTextSuggestions(for word: String) -> [CandidateSuggestion] {
    QuickTextStore.shared.candidateEntries(matching: word)
      .enumerated()
      .map { offset, entry in
        CandidateSuggestion(
          index: QuickTextStore.candidateIndex,
          label: "快",
          text: entry.content,
          title: entry.title.isEmpty ? "快捷文本 \(offset + 1)" : entry.title,
          isAutocomplete: offset == 0,
          subtitle: entry.trigger,
          additionalInfo: [
            "quickTextId": entry.id,
            "pendingDeleteCount": word.count,
          ]
        )
      }
  }

  // MARK: - Implementations KeyboardController

  open func adjustTextPosition(byCharacterOffset offset: Int) {
    textDocumentProxy.adjustTextPosition(byCharacterOffset: offset)
  }

  open func deleteBackward() {
    guard !rimeContext.userInputKey.isEmpty else {
      // 获取光标前后上下文，用于删除需要光标居中的符号
      let beforeInput = self.textDocumentProxy.documentContextBeforeInput ?? ""
      let afterInput = self.textDocumentProxy.documentContextAfterInput ?? ""
      let text = String(beforeInput.suffix(1) + afterInput.prefix(1))
      // 光标可以居中的符号，需要成对删除
      if keyboardContext.cursorBackOfSymbols(key: text) {
        self.textDocumentProxy.adjustTextPosition(byCharacterOffset: 1)
        self.textDocumentProxy.deleteBackward(times: 2)
        // GURU: 成对符号删除 2 个字符
        guruDeleteChars(2)
      } else {
        textDocumentProxy.deleteBackward(range: keyboardBehavior.backspaceRange)
        // GURU: 删除 1 个字符
        guruDeleteLastChar()
      }
      // 英文模式下删除后同步更新候选
      if EnglishSuggestionPolicy.isEnabled(
        for: keyboardContext.keyboardType,
        allowChineseKeyboard: keyboardContext.enableEnglishSuggestionsOnChineseKeyboard
      ) {
        updateEnglishSuggestions()
      }
      return
    }

    // 拼音九宫格处理
    if keyboardContext.keyboardType.isChineseNineGrid {
      if let selectCandidatePinyin = rimeContext.selectCandidatePinyin {
        if let t9pinyin = pinyinToT9Mapping[selectCandidatePinyin.0] {
          let handled = rimeContext.tryHandleReplaceInputTexts(t9pinyin, startPos: selectCandidatePinyin.1, count: selectCandidatePinyin.2)
          Logger.statistics.info("change input text handled: \(handled)")
        }
        rimeContext.selectCandidatePinyin = nil
        return
      }
    }

    // 非九宫格处理
    rimeContext.deleteBackward()
  }

  open func deleteBackward(times: Int) {
    textDocumentProxy.deleteBackward(times: times)
    // GURU: 批量删除
    guruDeleteChars(times)
  }

  open func insertSymbol(_ symbol: Symbol) {
    // 检测是否需要顶字上屏
    if !rimeContext.userInputKey.isEmpty {
      // 内嵌模式需要先清空
      if keyboardContext.enableEmbeddedInputMode {
        self.textDocumentProxy.setMarkedText("", selectedRange: NSMakeRange(0, 0))
      }
      // fix: 内嵌模式问题
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.001) { [weak self] in
        guard let self = self else { return }
        // 顶码上屏
        if keyboardContext.swipePaging {
          if let firstCandidate = self.rimeContext.suggestions.first {
            self.textDocumentProxy.insertText(firstCandidate.text)
            self.guruAppendText(firstCandidate.text)
          }
        } else {
          if let commit = self.rimeContext.rimeContext?.commitTextPreview {
            self.textDocumentProxy.insertText(commit)
            self.guruAppendText(commit)
          }
        }
        self.rimeContext.reset()
        self.insertTextPatch(symbol.char)
        // 顶字上屏后检查计算器
        self.rimeContext.checkCalculator()
      }
      return
    }

    self.insertTextPatch(symbol.char)
    // 非组字状态下输入符号后检查计算器
    rimeContext.checkCalculator()
  }

  open func insertText(_ text: String) {
    if EnglishSuggestionPolicy.isEnabled(
      for: keyboardContext.keyboardType,
      allowChineseKeyboard: keyboardContext.enableEnglishSuggestionsOnChineseKeyboard
    ) {
      textDocumentProxy.insertText(text)
      // GURU: 记录直接输入的文本（英文字符、空格等）
      guruAppendText(text)
      learnEnglishWordIfNeeded(afterInserting: text)
      // 英文模式：插入字符后更新系统词库候选
      updateEnglishSuggestions()
      return
    }

    // 字母输入模式，不经过 rime 引擎
    // if rimeContext.asciiMode {
    //  textDocumentProxy.insertText(text)
    //  return
    // }

    // rime 引擎处理
    let handled = rimeContext.tryHandleInputText(text)
    if !handled {
      Logger.statistics.error("try handle input text: \(text), handle false")
      insertTextPatch(text)
      // RIME 未处理的输入也检查计算器
      rimeContext.checkCalculator()
      return
    }
  }

  open func insertQuickText(id: String) {
    guard QuickTextStore.shared.isEnabled,
          let entry = QuickTextStore.shared.entry(id: id),
          entry.isEnabled,
          entry.allowDirectInsert,
          !entry.content.isEmpty else { return }

    if !rimeContext.userInputKey.isEmpty {
      rimeContext.reset()
    }

    textDocumentProxy.insertText(entry.content)
    guruAppendText(entry.content)
  }

  open func selectNextKeyboard() {
    // advanceToNextInputMode()
  }

  open func selectNextLocale() {
//    keyboardContext.selectNextLocale()
  }

  open func setKeyboardType(_ type: KeyboardType) {
    // TODO: 键盘切换
//    if !rimeContext.userInputKey.isEmpty, type.isCustom || type.isChinesePrimaryKeyboard || type.isChineseNineGrid || type.isAlphabetic {
//      textDocumentProxy.insertText(rimeContext.userInputKey)
//      rimeContext.reset()
//    }
    keyboardContext.setKeyboardType(type)
  }

  open func setKeyboardCase(_ casing: KeyboardCase) {
    if keyboardContext.keyboardType.isChinesePrimaryKeyboard {
      keyboardContext.setKeyboardType(.chinese(casing))
      return
    }

    if case .custom(let name, _) = keyboardContext.keyboardType {
      keyboardContext.setKeyboardType(.custom(named: name, case: casing))
      return
    }

    keyboardContext.setKeyboardType(.alphabetic(casing))
  }

  open func openUrl(_ url: URL?) {
    guard let url else { return }

    if let extensionContext {
      extensionContext.open(url) { [weak self] success in
        if !success {
          Logger.statistics.error("openUrl failed via extensionContext: \(url.absoluteString)")
        }
        // Keep fallback behavior for compatibility with older paths.
        guard !success else { return }
        self?.openUrlViaApplicationFallback(url)
      }
      return
    }

    openUrlViaApplicationFallback(url)
  }

  private func openUrlViaApplicationFallback(_ url: URL) {
    if openUrlViaSharedApplicationModern(url) {
      return
    }
    openUrlViaResponderChain(url)
  }

  private func openUrlViaResponderChain(_ url: URL) {
    var responder = self as UIResponder?
    while let r = responder {
      if openUrlWithLegacyApplicationObject(r, url: url, source: "responder 链") {
        return
      }
      responder = r.next
    }

    guard let application = sharedUIApplicationObject() else { return }

    _ = openUrlWithLegacyApplicationObject(application, url: url, source: "sharedApplication")
  }

  private func sharedUIApplicationObject() -> NSObject? {
    guard let uiApplication = NSClassFromString("UIApplication") as? NSObject.Type else { return nil }
    let sharedSelector = sel_registerName("sharedApplication")
    guard uiApplication.responds(to: sharedSelector),
          let unmanaged = uiApplication.perform(sharedSelector),
          let application = unmanaged.takeUnretainedValue() as? NSObject else { return nil }
    guard application.isKind(of: uiApplication) else {
      LogService.shared.log("跳过 sharedApplication 唤起：对象类型异常 \(String(describing: type(of: application)))", level: .warn, tag: "KeyboardURL")
      return nil
    }
    return application
  }

  private func openUrlViaSharedApplicationModern(_ url: URL) -> Bool {
    guard let application = sharedUIApplicationObject() else { return false }
    let openSelector = sel_registerName("openURL:options:completionHandler:")
    guard application.responds(to: openSelector),
          let method = application.method(for: openSelector) else {
      LogService.shared.log("sharedApplication 不支持 UIApplication.openURL:options:completionHandler:", level: .warn, tag: "KeyboardURL")
      return false
    }

    typealias ModernOpenURL = @convention(c) (AnyObject, Selector, NSURL, NSDictionary, AnyObject?) -> Void
    let open = unsafeBitCast(method, to: ModernOpenURL.self)
    open(application, openSelector, url as NSURL, NSDictionary(), nil)
    LogService.shared.log("sharedApplication 已发起 UIApplication.openURL:options:completionHandler: url=\(url.absoluteString)", level: .warn, tag: "KeyboardURL")
    return true
  }

  private func openUrlWithLegacyApplicationObject(_ application: NSObject, url: URL, source: String) -> Bool {
    let openURLSelector = sel_registerName("openURL:")
    if application.responds(to: openURLSelector), let method = application.method(for: openURLSelector) {
      typealias LegacyOpenURL = @convention(c) (AnyObject, Selector, NSURL) -> Bool
      let open = unsafeBitCast(method, to: LegacyOpenURL.self)
      let accepted = open(application, openURLSelector, url as NSURL)
      LogService.shared.log("\(source) UIApplication.openURL: accepted=\(accepted) url=\(url.absoluteString)", level: accepted ? .info : .error, tag: "KeyboardURL")
      return accepted
    }

    let privateOpenURLSelector = sel_registerName("_openURL:")
    if application.responds(to: privateOpenURLSelector), let method = application.method(for: privateOpenURLSelector) {
      typealias PrivateOpenURL = @convention(c) (AnyObject, Selector, NSURL) -> Bool
      let open = unsafeBitCast(method, to: PrivateOpenURL.self)
      let accepted = open(application, privateOpenURLSelector, url as NSURL)
      LogService.shared.log("\(source) UIApplication._openURL: accepted=\(accepted) url=\(url.absoluteString)", level: accepted ? .warn : .error, tag: "KeyboardURL")
      return accepted
    }
    return false
  }

  open func resetInputEngine() {
    rimeContext.reset()
  }

  open func insertRimeKeyCode(_ keyCode: Int32) {
    guard rimeContext.tryHandleInputCode(keyCode) else {
      tryHandleSpecificCode(keyCode)
      return
    }
  }

  open func returnLastKeyboard() {
    keyboardContext.setKeyboardType(keyboardContext.returnKeyboardType())
  }

  // MARK: - Syncing

  /**
   Perform a text context sync.

   执行文本上下文同步。

   This is performed anytime the text is changed to ensure
   that ``keyboardTextContext`` is synced with the current
   text document context content.

   在更改文本时执行此操作，以确保 ``keyboardTextContext`` 与当前文本文档上下文内容同步。
   */
  open func performTextContextSync() {
    textContextSyncWorkItem?.cancel()
    let workItem = DispatchWorkItem { [weak self] in
      guard let self else { return }
      self.keyboardTextContext.sync(with: self)
      self.textContextSyncWorkItem = nil
    }
    textContextSyncWorkItem = workItem
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: workItem)
  }

  // MARK: - Autocomplete

  /**
   The text that is provided to the ``autocompleteProvider``
   when ``performAutocomplete()`` is called.

   调用 ``performAutocomplete()`` 时提供给 ``autocompleteProvider`` 的文本。

   By default, the text document proxy's current word will
   be used. You can override this property to change that.

   默认情况下，将使用文本文档代理的当前单词。
   您可以覆盖此属性来更改。
   */
  open var autocompleteText: String? {
    textDocumentProxy.currentWord
  }

  /**
   Insert an autocomplete suggestion into the document.

   在文档中插入自动完成建议。

   By default, this call the `insertAutocompleteSuggestion`
   in the text document proxy, and then triggers a release
   in the keyboard action handler.

   默认情况下，这会调用文本文档代理中的 `insertAutocompleteSuggestion`，
   然后在键盘操作 handler 中触发 .release 操作。
   */
  open func insertAutocompleteSuggestion(_ suggestion: AutocompleteSuggestion) {
    textDocumentProxy.insertAutocompleteSuggestion(suggestion)
    keyboardActionHandler.handle(.release, on: .character(""))
  }

  /**
   Whether or not autocomplete is enabled.

   是否启用自动完成功能。

   By default, autocomplete is enabled as long as
   ``AutocompleteContext/isEnabled`` is `true`.

   默认情况下，只要 ``AutocompleteContext/isEnabled`` 为 `true`，自动完成功能就会启用。
   */
  open var isAutocompleteEnabled: Bool {
    autocompleteContext.isEnabled
  }

  /**
   Perform an autocomplete operation.

   执行自动完成操作。

   You can override this function to extend or replace the
   default logic. By default, it uses the `currentWord` of
   the ``textDocumentProxy`` to perform autocomplete using
   the current ``autocompleteProvider``.

   您可以重载此函数来扩展或替换默认逻辑。
   默认情况下，它会使用 ``textDocumentProxy`` 的 `currentWord`
   来使用当前的 ``autocompleteProvider`` 执行自动完成。
   */
  open func performAutocomplete() {
    guard isAutocompleteEnabled else { return }
    guard let text = autocompleteText else { return resetAutocomplete() }
    autocompleteProvider.autocompleteSuggestions(for: text) { [weak self] result in
      self?.updateAutocompleteContext(with: result)
    }
  }

  /**
   Reset the current autocomplete state.

   重置当前的自动完成状态。

   You can override this function to extend or replace the
   default logic. By default, it resets the suggestions in
   the ``autocompleteContext``.

   您可以重载此函数来扩展或替换默认逻辑。
   默认情况下，它会重置 ``autocompleteContext`` 中的 suggestion。
   */
  open func resetAutocomplete() {
    autocompleteContext.reset()
  }

}

// MARK: - Private Functions

private extension KeyboardInputViewController {
  func resetTransientKeyboardPresentationState() {
    if keyboardContext.candidatesViewState != .collapse {
      keyboardContext.candidatesViewState = .collapse
    }
  }

  /// 刷新属性
  func refreshProperties() {
    refreshLayoutProvider()
    refreshCalloutActionContext()
  }

  /// 刷新呼出操作上下文
  func refreshCalloutActionContext() {
    calloutContext.action = ActionCalloutContext(
      actionHandler: keyboardActionHandler,
      actionProvider: calloutActionProvider
    )
  }

  /// 刷新布局 Provider
  func refreshLayoutProvider() {
    keyboardLayoutProvider.register(
      inputSetProvider: inputSetProvider
    )
  }

  func scheduleDeferredStartupCollectionWork() {
    guard HamsterConstants.isKeyboardStartupCollectionWorkEnabled else { return }
    clipboardStartupWorkItem?.cancel()
    let workItem = DispatchWorkItem { [weak self] in
      guard let self else { return }
      guard GURUPrivacyService.shared.isCollectionEnabled else { return }

      // Pasteboard item scanning can block the keyboard extension. Keep it off
      // the first-render path so taps and haptics are responsive immediately.
      ClipboardMonitorService.shared.refreshSourceAppMetadata()
      ClipboardMonitorService.shared.checkAndRecord()
      self.guruRefreshClipboardSourcePrompt()
      self.startClipboardPollingIfNeeded()

      Task.detached(priority: .background) {
        await AutoInsightService.shared.runIfNeeded()
      }

      Task.detached(priority: .background) {
        await SmartFreqService.shared.runIfNeeded()
      }
    }
    clipboardStartupWorkItem = workItem
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: workItem)
  }

  func startClipboardPollingIfNeeded() {
    guard clipboardTimer == nil else { return }
    clipboardTimer = Timer.scheduledTimer(withTimeInterval: 4.0, repeats: true) { [weak self] _ in
      guard let self else { return }
      guard GURUPrivacyService.shared.isCollectionEnabled else { return }
      ClipboardMonitorService.shared.checkAndRecord()
      self.guruRefreshClipboardSourcePrompt()
    }
    clipboardTimer?.tolerance = 1.0
  }

  /**
   Set up an initial width to avoid broken SwiftUI layouts.

   设置键盘初始宽度，以避免 SwiftUI 布局被破坏。
   */
  func setupInitialWidth() {
    view.frame.size.width = UIScreen.main.bounds.width
    Logger.statistics.debug("view frame width: \(UIScreen.main.bounds.width)")
  }

  /**
   Setup locale observation to handle locale-based changes.

   设置本地化观测，以处理基于本地化的更改。
   */
  func setupLocaleObservation() {
//    keyboardContext.$locale.sink { [weak self] in
//      guard let self = self else { return }
//      let locale = $0
//      self.primaryLanguage = locale.identifier
//      self.autocompleteProvider.locale = locale
//    }.store(in: &cancellables)
  }

  /**
   Set up the standard next keyboard button behavior.

   设置标准的下一个键盘按钮行为。
   */
  func setupNextKeyboardBehavior() {
    NextKeyboardController.shared = self
  }

  var needNumberKeyboard: Bool {
    switch textDocumentProxy.keyboardType {
    case .numbersAndPunctuation, .numberPad, .phonePad, .decimalPad, .asciiCapableNumberPad: return true
    default: return false
    }
  }

  /**
   RIME 引擎设置
   */
  func setupRIME() {
    if !didConfigureRIMEHandlers {
      didConfigureRIMEHandlers = true
      // 注入光标前文本获取器，供计算器功能使用
      rimeContext.documentContextBeforeInput = { [weak self] in
        self?.textDocumentProxy.documentContextBeforeInput
      }
      rimeContext.candidateSelectionHandler = { [weak self] event in
        self?.handleCandidateSelectionEvent(event)
      }
    }

    guard !isRIMEStartupScheduled else { return }
    isRIMEStartupScheduled = true

    // 异步 RIME 引擎启动
    Task.detached { [weak self] in
      guard let self else { return }
//      if await rimeContext.isRunning {
//        Logger.statistics.debug("shutdown rime engine")
//        // 这里关闭引擎是为了使 RIME 内存中的自造词落盘。
//        await shutdownRIME()
//      }

      // 检测是否需要覆盖 RIME 目录
      // let overrideRimeDirectory = UserDefaults.hamster.overrideRimeDirectory

      // 检测对 appGroup 路径下是否有写入权限，如果没有写入权限，则需要将 appGroup 下文件复制到键盘的 Sandbox 路径下
//      if await !self.hasFullAccess {
//        do {
//          try FileManager.syncAppGroupUserDataDirectoryToSandbox(override: overrideRimeDirectory)
//
//          // 注意：如果没有开启键盘完全访问权限，则无权对 UserDefaults.hamster 写入
//          UserDefaults.hamster.overrideRimeDirectory = false
//        } catch {
//          Logger.statistics.error("FileManager.syncAppGroupUserDataDirectoryToSandbox(override: \(overrideRimeDirectory)) error: \(error.localizedDescription)")
//        }
//      }

      guard await !rimeContext.isRunning else {
        await MainActor.run { self.isRIMEStartupScheduled = false }
        return
      }

      guard await MainActor.run(body: { self.isKeyboardViewVisible }) else {
        await MainActor.run { self.isRIMEStartupScheduled = false }
        return
      }

      if let maximumNumberOfCandidateWords = await keyboardContext.hamsterConfiguration?.rime?.maximumNumberOfCandidateWords {
        await rimeContext.setMaximumNumberOfCandidateWords(maximumNumberOfCandidateWords)
      }

      if let swipePaging = await keyboardContext.hamsterConfiguration?.toolbar?.swipePaging {
        await rimeContext.setUseContextPaging(swipePaging == false)
      }

      await rimeContext.start(hasFullAccess: true)

      guard await MainActor.run(body: { self.isKeyboardViewVisible }) else {
        await rimeContext.shutdown()
        await MainActor.run { self.isRIMEStartupScheduled = false }
        return
      }

      let simplifiedModeKey = await keyboardContext.hamsterConfiguration?.rime?.keyValueOfSwitchSimplifiedAndTraditional ?? ""
      await rimeContext.syncTraditionalSimplifiedChineseMode(simplifiedModeKey: simplifiedModeKey)

      if await MainActor.run(body: { !self.isKeyboardViewVisible }) {
        await rimeContext.shutdown()
      }
      await MainActor.run { self.isRIMEStartupScheduled = false }
    }
  }

  func shutdownRIME() {
    guard rimeContext.isRunning else { return }
    /// 停止引擎，触发自造词等数据落盘
    rimeContext.shutdown()

    /// 重新启动引擎
    /// rimeContext.start(hasFullAccess: hasFullAccess)
  }

  /// Combine 观测 RIME 引擎中的用户输入及上屏文字
  func setupCombineRIMEInput() {
    rimeContext.userInputKeyPublished
      .receive(on: DispatchQueue.main)
      .sink { [weak self] inputText in
        guard let self = self else { return }
        self.typoTrackInputChange(inputText)

        // 获取与清空在一起，防止重复上屏
        var commitText = self.rimeContext.commitText
        self.rimeContext.resetCommitText()

        // 特殊候选（计算器/英文补全）选中后，需要先删除上文中的原输入
        let pendingDeleteCount = self.rimeContext.pendingCommitDeleteCount
        self.rimeContext.pendingCommitDeleteCount = 0
        if !commitText.isEmpty, pendingDeleteCount > 0 {
          for _ in 0 ..< pendingDeleteCount {
            self.textDocumentProxy.deleteBackward()
          }
        }

        // 写入上屏文字
        if !commitText.isEmpty {
          // 九宫格编码转换
          if keyboardContext.keyboardType.isChineseNineGrid {
            commitText = commitText.replaceT9pinyin
          }

          self.textDocumentProxy.setMarkedText("", selectedRange: NSRange(location: 0, length: 0))

          // 写入 userInputKey
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.001) {
            self.insertTextPatch(commitText)
          }
        }

        // 非嵌入模式在 CandidateWordsView.swift 中处理，直接输入 Label 中
        guard self.keyboardContext.enableEmbeddedInputMode else { return }

        // 写入 userInputKey
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.001) {
          if self.keyboardContext.keyboardType.isChineseNineGrid {
            let t9UserInputKey = self.rimeContext.t9UserInputKey
            self.textDocumentProxy.setMarkedText(t9UserInputKey, selectedRange: NSMakeRange(t9UserInputKey.utf8.count, 0))
            return
          }
          self.textDocumentProxy.setMarkedText(inputText, selectedRange: NSMakeRange(inputText.utf8.count, 0))
        }
      }
      .store(in: &cancellables)

//    rimeContext.registryHandleUserInputKeyChanged { [weak self] inputText in
//      guard let self = self else { return }
//
//      // 获取与清空在一起，防止重复上屏
//      let commitText = self.rimeContext.commitText
//      self.rimeContext.resetCommitText()
//
//      // 写入上屏文字
//      if !commitText.isEmpty {
//        self.textDocumentProxy.setMarkedText("", selectedRange: NSRange(location: 0, length: 0))
//
//        // 写入 userInputKey
//        DispatchQueue.main.asyncAfter(deadline: .now() + 0.001) {
//          self.insertTextPatch(commitText)
//        }
//      }
//
//      // 非嵌入模式在 CandidateWordsView.swift 中处理，直接输入 Label 中
//      guard self.keyboardContext.enableEmbeddedInputMode else { return }
//
//      // 写入 userInputKey
//      DispatchQueue.main.asyncAfter(deadline: .now() + 0.001) {
//        if self.keyboardContext.keyboardType.isChineseNineGrid {
//          let t9UserInputKey = self.rimeContext.t9UserInputKey
//          self.textDocumentProxy.setMarkedText(t9UserInputKey, selectedRange: NSMakeRange(t9UserInputKey.utf8.count, 0))
//          return
//        }
//        self.textDocumentProxy.setMarkedText(inputText, selectedRange: NSMakeRange(inputText.utf8.count, 0))
//      }
//    }
  }

  /// 在 ``textDocumentProxy`` 的文本发生变化后，尝试更改为首选键盘类型
  func tryChangeToPreferredKeyboardTypeAfterTextDidChange() {
    let context = keyboardContext
    let shouldSwitch = keyboardBehavior.shouldSwitchToPreferredKeyboardTypeAfterTextDidChange()
    guard shouldSwitch else { return }
    setKeyboardType(context.preferredKeyboardType)
  }

  func applyAutomaticLanguageSwitchIfNeeded() {
    guard rimeContext.userInputKey.isEmpty else { return }
    guard let keyboardType = textDocumentProxy.keyboardType else { return }

    let shouldUseAlphabetic = keyboardType == .emailAddress || keyboardType == .URL || keyboardType == .webSearch
    if shouldUseAlphabetic {
      if !keyboardContext.keyboardType.isAlphabetic {
        keyboardContext.setKeyboardType(.alphabetic(.lowercased))
        didAutoSwitchToAlphabetic = true
      }
      return
    }

    if didAutoSwitchToAlphabetic, keyboardContext.keyboardType.isAlphabetic {
      keyboardContext.setKeyboardType(keyboardContext.selectKeyboard)
      didAutoSwitchToAlphabetic = false
    }
  }

  func learnEnglishWordIfNeeded(afterInserting text: String) {
    guard text.contains(where: { $0.isWhitespace || $0.isNewline || ".,!?;:)".contains($0) }) else { return }
    let before = textDocumentProxy.documentContextBeforeInput ?? ""
    let tokens = before.components(separatedBy: CharacterSet.whitespacesAndNewlines)
    guard tokens.count >= 2 else { return }
    let previous = tokens[tokens.count - 2].trimmingCharacters(in: CharacterSet(charactersIn: ".,!?;:()[]{}\"'"))
    guard previous.count >= 2, previous.allSatisfy({ $0.isLetter || $0 == "'" }) else { return }
    EnglishWordFrequencyStore.shared.record(word: previous)
  }

  func isLikelyCodeInputContext() -> Bool {
    let before = textDocumentProxy.documentContextBeforeInput ?? ""
    guard before.count >= 2 else { return false }
    if before.contains("\n"),
       before.range(of: #"[{}\[\]();=<>]"#, options: .regularExpression) != nil {
      return true
    }
    return false
  }

  func codeSnippet(for token: String) -> String? {
    let key = token.lowercased()
    switch key {
    case "fn": return "func "
    case "imp": return "import "
    case "ret": return "return "
    case "pri": return "print()"
    case "cl": return "console.log()"
    default: return nil
    }
  }

  /**
   Update the autocomplete context with a certain result.

   根据特定结果更新自动完成的上下文。

   This is performed async to avoid that any network-based
   operations update the context from a background thread.

   这是同步执行的，需要避免任何基于网络的操作从后台线程更新上下文。
   */
  func updateAutocompleteContext(with result: AutocompleteResult) {
    DispatchQueue.main.async { [weak self] in
      guard let context = self?.autocompleteContext else { return }
      switch result {
      case .failure(let error): context.lastError = error
      case .success(let result): context.suggestions = result
      }
    }
  }

  /// 上屏补丁：增加了成对符号/光标回退/返回主键盘的支持
  func insertTextPatch(_ insertText: String) {
    // GURU: 记录 RIME/符号上屏内容
    guruAppendText(insertText)

    // 替换为成对符号
    let text = keyboardContext.getPairSymbols(insertText)

    // 检测光标是否需要回退
    if keyboardContext.cursorBackOfSymbols(key: text) {
      // 检测是否有选中的文字，可以居中的光标将自动包裹选中的文本
      if text.count > 0, text.count % 2 == 0 {
        let selectText = textDocumentProxy.selectedText ?? ""
        let halfLength = text.count / 2
        let firstHalf = String(text.prefix(halfLength))
        let secondHalf = String(text.suffix(halfLength))
        textDocumentProxy.insertText("\(firstHalf)\(selectText)\(secondHalf)")
        // 如果选中的文字为空，将光标挪到中间，否则不用移动
        let offset = selectText.count == 0 ? halfLength : 0
        self.adjustTextPosition(byCharacterOffset: -offset)
      } else {
        textDocumentProxy.insertText(text)
        self.adjustTextPosition(byCharacterOffset: -1)
      }
    } else {
      textDocumentProxy.insertText(text)
    }

    // 检测是否需要返回主键盘
    let returnToPrimaryKeyboard = keyboardContext.returnToPrimaryKeyboardOfSymbols(key: insertText)
    if returnToPrimaryKeyboard {
      keyboardContext.setKeyboardType(keyboardContext.returnKeyboardType())
    }
  }
}

// MARK: - GURU 输入采集

extension KeyboardInputViewController {
  var textContextSyncWorkItem: DispatchWorkItem? {
    get { objc_getAssociatedObject(self, &AssociatedKeys.textContextSyncWorkItem) as? DispatchWorkItem }
    set { objc_setAssociatedObject(self, &AssociatedKeys.textContextSyncWorkItem, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
  }

  /// 是否由上下文自动切到了英文键盘（用于离开场景后恢复）
  var didAutoSwitchToAlphabetic: Bool {
    get { objc_getAssociatedObject(self, &AssociatedKeys.autoSwitchedToAlphabetic) as? Bool ?? false }
    set { objc_setAssociatedObject(self, &AssociatedKeys.autoSwitchedToAlphabetic, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
  }

  /// 当前是否处于一次候选选择前的组字追踪阶段
  var typoTrackingActive: Bool {
    get { objc_getAssociatedObject(self, &AssociatedKeys.typoTrackingActive) as? Bool ?? false }
    set { objc_setAssociatedObject(self, &AssociatedKeys.typoTrackingActive, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
  }

  /// 本次组字追踪开始时间
  var typoTrackingStartedAt: Date? {
    get { objc_getAssociatedObject(self, &AssociatedKeys.typoTrackingStartedAt) as? Date }
    set { objc_setAssociatedObject(self, &AssociatedKeys.typoTrackingStartedAt, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
  }

  /// 上一帧组字串快照
  var typoLastComposingText: String {
    get { objc_getAssociatedObject(self, &AssociatedKeys.typoLastComposingText) as? String ?? "" }
    set { objc_setAssociatedObject(self, &AssociatedKeys.typoLastComposingText, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
  }

  /// 本次组字中累计删除字符数
  var typoDeleteCount: Int {
    get { objc_getAssociatedObject(self, &AssociatedKeys.typoDeleteCount) as? Int ?? 0 }
    set { objc_setAssociatedObject(self, &AssociatedKeys.typoDeleteCount, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
  }

  /// 删除后累计重打字符数
  var typoRetypeCount: Int {
    get { objc_getAssociatedObject(self, &AssociatedKeys.typoRetypeCount) as? Int ?? 0 }
    set { objc_setAssociatedObject(self, &AssociatedKeys.typoRetypeCount, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
  }

  /// 是否发生过删除
  var typoHasDelete: Bool {
    get { objc_getAssociatedObject(self, &AssociatedKeys.typoHasDelete) as? Bool ?? false }
    set { objc_setAssociatedObject(self, &AssociatedKeys.typoHasDelete, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
  }

  /// 操作轨迹（便于离线分析）
  var typoOperationTrace: [String] {
    get { objc_getAssociatedObject(self, &AssociatedKeys.typoOperationTrace) as? [String] ?? [] }
    set { objc_setAssociatedObject(self, &AssociatedKeys.typoOperationTrace, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
  }

  /// 本次 session 累积的完整文本
  var guruTextBuffer: String {
    get { objc_getAssociatedObject(self, &AssociatedKeys.textBuffer) as? String ?? "" }
    set { objc_setAssociatedObject(self, &AssociatedKeys.textBuffer, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
  }

  /// 本次 session 开始时间
  var guruSessionStartTime: Date {
    get { objc_getAssociatedObject(self, &AssociatedKeys.sessionStartTime) as? Date ?? Date() }
    set { objc_setAssociatedObject(self, &AssociatedKeys.sessionStartTime, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
  }

  /// 键盘弹出瞬间捕获的光标周围已有文本（打字前快照，与本次 session 输入无重叠）
  var guruInitialContext: String {
    get { objc_getAssociatedObject(self, &AssociatedKeys.initialContext) as? String ?? "" }
    set { objc_setAssociatedObject(self, &AssociatedKeys.initialContext, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
  }

  /// 本次 session 是否因输入类型过滤而被屏蔽
  var isCurrentSessionBlocked: Bool {
    get { objc_getAssociatedObject(self, &AssociatedKeys.sessionBlocked) as? Bool ?? false }
    set { objc_setAssociatedObject(self, &AssociatedKeys.sessionBlocked, newValue, .OBJC_ASSOCIATION_RETAIN_NONATOMIC) }
  }

  /// 开启新 session，同时快照当前输入框已有内容作为上下文
  func guruBeginSession() {
    guruTextBuffer = ""
    guruSessionStartTime = Date()
    let beforeSnapshot = textDocumentProxy.documentContextBeforeInput ?? ""
    let lastSelectedApp = UserDefaults(suiteName: HamsterConstants.appGroupName)?
      .string(forKey: HamsterConstants.guruLastSelectedSourceAppKey)?
      .trimmingCharacters(in: .whitespacesAndNewlines)
    let normalizedLastSelectedApp = (lastSelectedApp?.isEmpty == false) ? lastSelectedApp : nil
    keyboardContext.defaultClipboardSourceApp = normalizedLastSelectedApp
    keyboardContext.confirmedClipboardSourceApp = normalizedLastSelectedApp
    keyboardContext.didDismissClipboardSourcePromptInSession = false
    keyboardContext.clipboardSourceAppPrompt = nil
    keyboardContext.shouldShowClipboardSourceConfirmPrompt = false
    keyboardContext.isClipboardSourceEditorVisible = false
    // 检测当前输入场景，决定本次 session 是否采集
    let category = guruDetectInputCategory()
    isCurrentSessionBlocked = InputTypeFilter.shared.isBlocked(category)
    guard !isCurrentSessionBlocked else { return }

    if keyboardContext.displaySourceAppButton {
      keyboardContext.clipboardSourceAppPrompt = ClipboardSourceAppService.shared.pendingSourceAppName()
      keyboardContext.shouldShowClipboardSourceConfirmPrompt = true
      keyboardContext.isClipboardSourceEditorVisible = true
    }

    // 捕获光标前后各一段文本，作为本次输入的背景语境
    let before = String(beforeSnapshot.suffix(300))
    let after  = String((textDocumentProxy.documentContextAfterInput  ?? "").prefix(100))
    let parts  = [before, after].filter { !$0.isEmpty }
    guruInitialContext = parts.joined(separator: "…")
  }

  /// 追加文本到 session buffer（隐私模式 / 类型被屏蔽时静默跳过）
  func guruAppendText(_ text: String) {
    guard !text.isEmpty,
          GURUPrivacyService.shared.isCollectionEnabled,
          !isCurrentSessionBlocked else { return }
    guruTextBuffer += text
  }

  /// 根据 textDocumentProxy 的多维信号推断当前输入场景类型
  func guruDetectInputCategory() -> InputCategory {
    // isSecureTextEntry 最高优先级
    if textDocumentProxy.isSecureTextEntry == true { return .password }

    // textContentType 语义声明
    if let ct = textDocumentProxy.textContentType {
      switch ct {
      case .password, .newPassword:            return .password
      case .creditCardNumber:                  return .payment
      case .oneTimeCode:                       return .otp
      case .username:                          return .login
      case .telephoneNumber:                   return .phone
      case .emailAddress:                      return .email
      case .name, .givenName, .familyName,
           .middleName, .namePrefix, .nameSuffix,
           .nickname:                          return .name
      case .fullStreetAddress,
           .streetAddressLine1, .streetAddressLine2,
           .addressCity, .addressState,
           .addressCityAndState, .countryName,
           .postalCode, .location, .sublocality: return .address
      case .organizationName, .jobTitle:       return .organization
      case .URL:                               return .url
      case .dateTime:                          return .dateTime
      case .flightNumber, .shipmentTrackingNumber: return .logistics
      default: break
      }
    }

    // keyboardType 次级信号
    switch textDocumentProxy.keyboardType {
    case .phonePad, .namePhonePad:  return .phone
    case .emailAddress:             return .email
    case .URL, .webSearch:          return .url
    default: break
    }

    // returnKeyType 作为搜索语境补充信号
    switch textDocumentProxy.returnKeyType {
    case .search, .google, .yahoo:  return .url
    default: break
    }

    return .general
  }

  /// 删除 buffer 最后一个字符（对应用户按删除键）
  func guruDeleteLastChar() {
    guard !guruTextBuffer.isEmpty else { return }
    guruTextBuffer.removeLast()
  }

  /// 删除 buffer 最后 N 个字符
  func guruDeleteChars(_ count: Int) {
    guard count > 0, !guruTextBuffer.isEmpty else { return }
    let removeCount = min(count, guruTextBuffer.count)
    guruTextBuffer.removeLast(removeCount)
  }

  /// 追踪组字串变化：统计“删除后又重打”的行为
  func typoTrackInputChange(_ inputText: String) {
    if inputText.isEmpty {
      // 组字结束但未选候选（如切走/取消），清理状态
      if typoTrackingActive {
        resetTypoTracking()
      }
      return
    }

    if !typoTrackingActive {
      typoTrackingActive = true
      typoTrackingStartedAt = Date()
      typoLastComposingText = inputText
      typoDeleteCount = 0
      typoRetypeCount = 0
      typoHasDelete = false
      typoOperationTrace = ["S:\(inputText)"]
      return
    }

    let previous = typoLastComposingText
    guard previous != inputText else { return }

    let previousCount = previous.count
    let currentCount = inputText.count

    if currentCount < previousCount {
      let delta = previousCount - currentCount
      typoDeleteCount += delta
      typoHasDelete = true
      appendTypoTrace("D-\(delta):\(inputText)")
    } else if currentCount > previousCount {
      let delta = currentCount - previousCount
      if typoHasDelete {
        typoRetypeCount += delta
        appendTypoTrace("R+\(delta):\(inputText)")
      } else {
        appendTypoTrace("I+\(delta):\(inputText)")
      }
    } else {
      appendTypoTrace("M:\(inputText)")
    }

    typoLastComposingText = inputText
  }

  /// 候选词选中事件：作为一次组字统计结束点
  func handleCandidateSelectionEvent(_ event: RimeContext.CandidateSelectionEvent) {
    defer { resetTypoTracking() }
    guard event.suggestion.index != QuickTextStore.candidateIndex else { return }
    guard typoTrackingActive else { return }
    guard typoHasDelete, typoRetypeCount > 0 else { return }

    let start = typoTrackingStartedAt ?? event.selectedAt
    let durationMs = max(0, Int(event.selectedAt.timeIntervalSince(start) * 1000))
    let keyTapTrace = keyboardContext.typingCorrectionKeyTapTrace

    let record = TypingCorrectionRecord(
      durationMs: durationMs,
      appContext: guruAppContext(),
      keyboardType: String(describing: keyboardContext.keyboardType),
      inputSchemaId: rimeContext.currentSchema?.schemaId,
      composingTextBeforeSelection: event.composingText,
      selectedCandidateText: event.suggestion.text,
      selectedCandidateIndex: event.index,
      deleteCount: typoDeleteCount,
      retypeCount: typoRetypeCount,
      operationTrace: typoOperationTrace,
      keyTapTrace: keyTapTrace
    )
    TypingCorrectionService.shared.save(record)
  }

  private func appendTypoTrace(_ line: String) {
    var trace = typoOperationTrace
    trace.append(line)
    if trace.count > 40 {
      trace = Array(trace.suffix(40))
    }
    typoOperationTrace = trace
  }

  private func resetTypoTracking() {
    typoTrackingActive = false
    typoTrackingStartedAt = nil
    typoLastComposingText = ""
    typoDeleteCount = 0
    typoRetypeCount = 0
    typoHasDelete = false
    typoOperationTrace = []
    keyboardContext.resetTypingCorrectionKeyTapTrace()
  }

  /// session 结束时保存（键盘收起）；隐私模式或类型被屏蔽时清空 buffer 但不保存
  func guruFinalizeSession() {
    let typed       = guruTextBuffer
    let startTime   = guruSessionStartTime
    let rawContext  = guruInitialContext
    let wasBlocked  = isCurrentSessionBlocked
    let confirmedClipboardApp = keyboardContext.confirmedClipboardSourceApp
    guruTextBuffer          = ""
    guruInitialContext      = ""
    keyboardContext.confirmedClipboardSourceApp = nil
    keyboardContext.clipboardSourceAppPrompt = nil
    keyboardContext.shouldShowClipboardSourceConfirmPrompt = false
    keyboardContext.didDismissClipboardSourcePromptInSession = false
    keyboardContext.defaultClipboardSourceApp = nil
    keyboardContext.isClipboardSourceEditorVisible = false
    isCurrentSessionBlocked = false

    guard GURUPrivacyService.shared.isCollectionEnabled, !wasBlocked else { return }

    // 去重：裁掉 context 尾部与 typed 头部的重叠部分
    // （同一输入框多次唤起键盘时，上次打的内容会出现在下次的 context 末尾）
    let context = guruDeduplicateContext(rawContext, typed: typed)
    let baseAppCtx = guruAppContext()
    var appCtx = baseAppCtx
    let resolvedClipboardApp: String
    if let confirmedClipboardApp, !confirmedClipboardApp.isEmpty {
      resolvedClipboardApp = confirmedClipboardApp
    } else {
      resolvedClipboardApp = "未知"
    }
    appCtx += " · 来源App:\(resolvedClipboardApp)"
    GURUDataService.shared.saveSession(GURUEntry(
      startTime: startTime,
      text: typed,
      context: context,
      appContext: appCtx
    ))
  }

  /// 会话中刷新一次剪贴板来源 app，供来源 App 归属选择使用
  func guruRefreshClipboardSourcePrompt() {
    guard keyboardContext.displaySourceAppButton else { return }
    guard !keyboardContext.didDismissClipboardSourcePromptInSession else { return }
    guard keyboardContext.confirmedClipboardSourceApp == nil else { return }
    keyboardContext.clipboardSourceAppPrompt = ClipboardSourceAppService.shared.pendingSourceAppName()
    keyboardContext.shouldShowClipboardSourceConfirmPrompt = true
  }

  /// 去重：若 context 尾部与 typed 前缀有重叠，裁掉重叠部分
  private func guruDeduplicateContext(_ context: String, typed: String) -> String? {
    guard !context.isEmpty else { return nil }
    guard !typed.isEmpty else { return context }

    // 若 typed 完全包含在 context 中（用户在已有文字中间插入），直接返回 context 即可
    if context.contains(typed) { return context }

    // 找 context 尾部与 typed 头部最长匹配，裁掉重叠
    let maxCheck = min(context.count, typed.count)
    for length in stride(from: maxCheck, through: 2, by: -1) {
      if context.suffix(length) == typed.prefix(length) {
        let trimmed = String(context.dropLast(length))
          .trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
      }
    }
    return context
  }

  /// 从 textDocumentProxy 的三类信号推断当前输入场景
  /// 注意：iOS 键盘扩展沙箱机制决定了无法获取宿主 app 的 bundle ID，
  /// 这是目前能拿到的最精细信息。
  func guruAppContext() -> String {
    // 优先从 textContentType 推断，它是 app 主动声明的语义，最准确
    if let ct = textDocumentProxy.textContentType {
      switch ct {
      case .username:             return "账号登录"
      case .password, .newPassword: return "密码输入"
      case .emailAddress:         return "Email"
      case .telephoneNumber:      return "电话号码"
      case .URL:                  return "链接/浏览器"
      case .name:                 return "姓名"
      case .givenName:            return "名字"
      case .familyName:           return "姓氏"
      case .organizationName:     return "组织名称"
      case .fullStreetAddress,
           .streetAddressLine1,
           .streetAddressLine2:   return "街道地址"
      case .addressCity:          return "城市"
      case .addressState:         return "省/州"
      case .addressCityAndState:  return "城市/省州"
      case .countryName:          return "国家"
      case .postalCode:           return "邮政编码"
      case .creditCardNumber:     return "信用卡号"
      case .oneTimeCode:          return "验证码"
      case .jobTitle:             return "职位"
      case .location:             return "地点"
      case .nickname:             return "昵称"
      case .sublocality:          return "地区"
      case .middleName:           return "中间名"
      case .namePrefix:           return "称谓"
      case .nameSuffix:           return "名称后缀"
      case .dateTime:             return "日期/时间"
      case .flightNumber:         return "航班号"
      case .shipmentTrackingNumber: return "快递单号"
      default: break
      }
    }

    // 次优：keyboardType，app 通常根据场景设置
    switch textDocumentProxy.keyboardType {
    case .emailAddress:           return "Email 输入"
    case .URL:                    return "URL/浏览器"
    case .webSearch:              return "网页搜索"
    case .twitter:                return "社交媒体"
    case .namePhonePad:           return "联系人"
    case .numberPad,
         .decimalPad,
         .asciiCapableNumberPad:  return "数字输入"
    case .phonePad:               return "电话号码"
    case .numbersAndPunctuation:  return "数字/符号"
    default: break
    }

    // 兜底：returnKeyType，根据按钮语义推断
    switch textDocumentProxy.returnKeyType {
    case .search, .google, .yahoo: return "搜索框"
    case .send:                    return "消息发送"
    case .go:                      return "跳转/确认"
    case .join:                    return "加入/提交"
    case .continue:                return "表单填写"
    default:                       break
    }

    return "通用文本"
  }
}

private enum AssociatedKeys {
  static var textContextSyncWorkItem = "textContextSyncWorkItem"
  static var autoSwitchedToAlphabetic = "autoSwitchedToAlphabetic"
  static var textBuffer = "guruTextBuffer"
  static var sessionStartTime = "guruSessionStartTime"
  static var initialContext = "guruInitialContext"
  static var sessionBlocked = "guruSessionBlocked"
  static var typoTrackingActive = "guruTypoTrackingActive"
  static var typoTrackingStartedAt = "guruTypoTrackingStartedAt"
  static var typoLastComposingText = "guruTypoLastComposingText"
  static var typoDeleteCount = "guruTypoDeleteCount"
  static var typoRetypeCount = "guruTypoRetypeCount"
  static var typoHasDelete = "guruTypoHasDelete"
  static var typoOperationTrace = "guruTypoOperationTrace"
}

extension UIKeyboardType {
  var isNumberType: Bool {
    switch self {
    // 数字键盘
    case .numberPad, .numbersAndPunctuation, .phonePad, .decimalPad, .asciiCapableNumberPad: return true
    default: return false
    }
  }
}
