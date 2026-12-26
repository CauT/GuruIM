import Combine
import Foundation
import HamsterKit
import UIKit

class GURUViewModel: ObservableObject {
  // MARK: - Published State (GURU)

  @Published var availableDates: [Date] = []
  @Published var selectedDates: Set<Date> = []
  @Published var previewEntries: [GURUEntry] = []
  @Published var previewDate: Date?
  @Published var isUploading: Bool = false
  @Published var uploadProgress: Double = 0
  @Published var statusMessage: String = ""
  @Published var totalEntryCount: Int = 0
  @Published var correctionEntryCount: Int = 0
  @Published var storageSize: String = ""

  // MARK: - Clipboard State

  @Published var clipboardEnabled: Bool = ClipboardMonitorService.shared.isEnabled


  // MARK: - AI State

  @Published var aiSelectedProvider: AIProvider = AIService.shared.selectedProvider
  @Published var aiSelectedModel: String = AIService.shared.selectedModel
  @Published var aiMessages: [AIMessage] = []
  @Published var aiIsLoading: Bool = false
  @Published var aiStatusMessage: String = ""
  @Published var savedPrompts: [AIPrompt] = AIService.shared.savedPrompts

  private let service = GURUDataService.shared
  private let correctionService = TypingCorrectionService.shared
  private let clipboardService = ClipboardMonitorService.shared
  private let aiService = AIService.shared

  // MARK: - Init

  init() { reload() }

  // MARK: - Data

  func reload() {
    let guruDates = service.availableDates()
    let correctionDates = correctionService.availableDates()
    availableDates = Array(Set(guruDates + correctionDates))
      .filter { entryCount(for: $0) > 0 }
      .sorted(by: >)
    totalEntryCount = service.totalEntryCount()
    correctionEntryCount = correctionService.totalCount()
    storageSize = formatBytes(service.localStorageSize())
    selectedDates = Set(availableDates)
    if let first = availableDates.first {
      loadPreview(for: first)
    } else {
      previewDate = nil
      previewEntries = []
    }
    clipboardEnabled = clipboardService.isEnabled
  }

  func toggleClipboardMonitor(_ enabled: Bool) {
    clipboardService.isEnabled = enabled
    clipboardEnabled = enabled
  }

  func loadPreview(for date: Date) {
    previewDate = date
    previewEntries = service.entries(for: date)
  }

  func toggleDateSelection(_ date: Date) {
    if selectedDates.contains(date) { selectedDates.remove(date) }
    else { selectedDates.insert(date) }
  }

  func selectAll() { selectedDates = Set(availableDates) }
  func deselectAll() { selectedDates = [] }

  // MARK: - iCloud Upload

  func uploadSelected(completion: @escaping (Bool) -> Void) {
    guard !selectedDates.isEmpty else { statusMessage = "请先选择要上传的日期"; completion(false); return }
    isUploading = true
    uploadProgress = 0
    statusMessage = "正在上传..."
    service.uploadToiCloud(
      dates: Array(selectedDates),
      progress: { [weak self] p in DispatchQueue.main.async { self?.uploadProgress = p } },
      completion: { [weak self] result in
        DispatchQueue.main.async {
          self?.isUploading = false
          switch result {
          case .success(let count): self?.statusMessage = "已上传 \(count) 个文件到 iCloud ✓"; completion(true)
          case .failure(let error): self?.statusMessage = "上传失败：\(error.localizedDescription)"; completion(false)
          }
        }
      }
    )
  }

  // MARK: - Export

  func exportMarkdown() -> String { service.exportMarkdown(dates: Array(selectedDates).sorted()) }

  func exportCorrectionsCSV() -> String {
    correctionService.exportCSV(dates: Array(selectedDates).sorted())
  }

  func exportFileURL() -> URL? {
    let markdown = exportMarkdown()
    let filename = "GURU-Export-\(Date().formatted(date: .abbreviated, time: .omitted)).md"
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
    try? markdown.write(to: url, atomically: true, encoding: .utf8)
    return url
  }

  func exportCorrectionsFileURL() -> URL? {
    let csv = exportCorrectionsCSV()
    let filename = "GURU-Corrections-\(Date().formatted(date: .abbreviated, time: .omitted)).csv"
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
    try? csv.write(to: url, atomically: true, encoding: .utf8)
    return url
  }

  // MARK: - Delete

  func deleteDate(_ date: Date) {
    deleteLocalRecords(for: date)
    reload()
  }

  func deleteSelected() {
    let dates = selectedDates
    dates.forEach { deleteLocalRecords(for: $0) }
    reload()
  }

  func deleteEntry(id: UUID) {
    guard let date = previewDate else { return }
    service.deleteEntry(id: id, for: date)
    previewEntries.removeAll { $0.id == id }
    totalEntryCount = service.totalEntryCount()
    if previewEntries.isEmpty {
      previewDate = nil
    }
    if entryCount(for: date) == 0 {
      availableDates.removeAll { $0 == date }
      selectedDates.remove(date)
    }
  }

  private func deleteLocalRecords(for date: Date) {
    service.deleteEntries(for: date)
    correctionService.deleteEntries(for: date)
  }

  /// 迁移旧的剪贴板记录到 GURU 存储
  func migrateClipboardEntries() {
    let clipDates = clipboardService.availableDates()
    guard !clipDates.isEmpty else { return }
    for date in clipDates {
      let entries = clipboardService.entries(for: date)
      for entry in entries {
        let text: String
        if entry.contentType == .image {
          text = "[图片: \(entry.imageFilename ?? "unknown")]"
        } else {
          text = entry.content
        }
        let guruEntry = GURUEntry(
          startTime: entry.timestamp,
          text: text,
          context: nil,
          appContext: "剪贴板/\(entry.contentType.rawValue)"
        )
        service.saveSession(guruEntry)
      }
      clipboardService.deleteEntries(for: date)
    }
  }

  // MARK: - AI

  func setProvider(_ provider: AIProvider) {
    aiService.selectedProvider = provider
    aiSelectedProvider = provider
    aiSelectedModel = provider.defaultModel
    aiService.selectedModel = aiSelectedModel
  }

  func setModel(_ model: String) {
    aiService.selectedModel = model
    aiSelectedModel = model
  }

  func setAPIKey(_ key: String, for provider: AIProvider) {
    aiService.setApiKey(key, for: provider)
  }

  func apiKey(for provider: AIProvider) -> String {
    aiService.apiKey(for: provider)
  }

  /// 构建携带选定日期数据的用户消息并发送
  /// 剪贴板记录已统一存储在 GURU 中，无需单独处理
  func sendAIQuery(prompt: AIPrompt) {
    var contextText = prompt.content

    if !selectedDates.isEmpty {
      contextText += "\n\n## 我的输入记录（选定日期）\n\n"
      contextText += service.exportMarkdown(dates: Array(selectedDates).sorted())
    }

    sendAIMessage(content: contextText)
  }

  func sendAIMessage(content: String) {
    guard !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
    aiMessages.append(AIMessage(role: "user", content: content))
    aiIsLoading = true
    aiStatusMessage = "AI 分析中..."

    aiService.chat(messages: aiMessages) { [weak self] result in
      DispatchQueue.main.async {
        self?.aiIsLoading = false
        switch result {
        case .success(let reply):
          self?.aiMessages.append(AIMessage(role: "assistant", content: reply))
          self?.aiStatusMessage = ""
        case .failure(let error):
          self?.aiStatusMessage = error.localizedDescription
        }
      }
    }
  }

  func clearAIConversation() {
    aiMessages = []
    aiStatusMessage = ""
  }

  func reloadSavedPrompts() {
    savedPrompts = aiService.savedPrompts
  }

  func savePrompt(_ prompt: AIPrompt) {
    if savedPrompts.contains(where: { $0.id == prompt.id }) {
      aiService.updatePrompt(prompt)
    } else {
      aiService.addPrompt(prompt)
    }
    reloadSavedPrompts()
  }

  func deletePrompt(id: UUID) {
    aiService.deletePrompt(id: id)
    reloadSavedPrompts()
  }

  // MARK: - Helpers

  func entryCount(for date: Date) -> Int {
    service.entries(for: date).count + correctionService.entries(for: date).count
  }
  func formattedDate(_ date: Date) -> String { GURUDataService.dateFormatter.string(from: date) }

  private func formatBytes(_ bytes: Int64) -> String {
    if bytes < 1024 { return "\(bytes) B" }
    if bytes < 1024 * 1024 { return String(format: "%.1f KB", Double(bytes) / 1024) }
    return String(format: "%.1f MB", Double(bytes) / (1024 * 1024))
  }
}
