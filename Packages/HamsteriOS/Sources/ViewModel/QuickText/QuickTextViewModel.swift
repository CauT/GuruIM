//
//  QuickTextViewModel.swift
//
//
//  Created by Codex on 2026/5/4.
//

import Foundation
import HamsterKit

final class QuickTextViewModel: ObservableObject {
  @Published private(set) var entries: [QuickTextEntry] = []
  @Published var isEnabled: Bool {
    didSet {
      QuickTextStore.shared.isEnabled = isEnabled
    }
  }

  init() {
    self.isEnabled = QuickTextStore.shared.isEnabled
    self.entries = QuickTextStore.shared.allEntries()
  }

  func reload() {
    isEnabled = QuickTextStore.shared.isEnabled
    entries = QuickTextStore.shared.allEntries()
  }

  func save(_ entry: QuickTextEntry) {
    QuickTextStore.shared.save(entry)
    reload()
  }

  func delete(_ entry: QuickTextEntry) {
    QuickTextStore.shared.delete(id: entry.id)
    reload()
  }

  func delete(at offsets: IndexSet) {
    let deleting = offsets.map { entries[$0] }
    deleting.forEach { QuickTextStore.shared.delete(id: $0.id) }
    reload()
  }

  func makeEmailEntry() -> QuickTextEntry {
    QuickTextEntry.blankEmail()
  }
}
