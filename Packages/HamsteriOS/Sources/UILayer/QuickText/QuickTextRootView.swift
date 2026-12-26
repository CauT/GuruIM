//
//  QuickTextRootView.swift
//
//
//  Created by Codex on 2026/5/4.
//

import HamsterKit
import SwiftUI

struct QuickTextRootView: View {
  @StateObject private var viewModel = QuickTextViewModel()
  @State private var editingEntry: QuickTextEntry?

  var body: some View {
    NavigationView {
      content
    }
    .navigationViewStyle(.stack)
    .sheet(item: $editingEntry) { entry in
      QuickTextEditorView(entry: entry) { saved in
        viewModel.save(saved)
      }
    }
    .onAppear {
      viewModel.reload()
    }
  }

  private var content: some View {
    List {
      Section {
        Toggle("启用快捷输入", isOn: $viewModel.isEnabled)
      } footer: {
        Text("关闭后，候选栏快捷文本和按键/滑动直插都会停止生效。")
      }

      Section {
        if viewModel.entries.isEmpty {
          Text("暂无快捷文本。点击右上角 + 添加邮箱或其他常用文本。")
            .foregroundColor(.secondary)
        } else {
          ForEach(viewModel.entries) { entry in
            Button {
              editingEntry = entry
            } label: {
              QuickTextEntryRow(entry: entry)
            }
            .buttonStyle(.plain)
          }
          .onDelete(perform: viewModel.delete(at:))
        }
      } header: {
        Text("常用文本")
      } footer: {
        Text("例如设置 yx -> 我的邮箱。输入 yx 时候选栏会出现“我的邮箱”，选中后上屏完整邮箱。")
      }

      Section("使用方式") {
        QuickTextHelpRow(title: "候选栏输入", detail: "开启“候选栏显示”后，输入触发码并选择候选即可上屏。")
        QuickTextHelpRow(title: "按键/滑动直插", detail: "开启“允许按键/滑动直插”后，可在键盘布局的划动操作里选择“快捷文本”。")
      }
    }
    .navigationTitle("快捷输入")
    .toolbar {
      ToolbarItem(placement: .navigationBarTrailing) {
        Button {
          editingEntry = viewModel.makeEmailEntry()
        } label: {
          Image(systemName: "plus")
        }
      }
    }
  }
}

private struct QuickTextEntryRow: View {
  let entry: QuickTextEntry

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack {
        Text(entry.title.isEmpty ? "未命名快捷文本" : entry.title)
          .font(.headline)
          .foregroundColor(.primary)
        Spacer()
        if !entry.isEnabled {
          Text("停用")
            .font(.caption)
            .foregroundColor(.secondary)
        }
      }
      Text("触发码：\(entry.trigger.isEmpty ? "未设置" : entry.trigger)")
        .font(.subheadline)
        .foregroundColor(.secondary)
      HStack(spacing: 8) {
        if entry.showInCandidates {
          Label("候选", systemImage: "text.bubble")
        }
        if entry.allowDirectInsert {
          Label("直插", systemImage: "keyboard")
        }
      }
      .font(.caption)
      .foregroundColor(.secondary)
    }
    .padding(.vertical, 4)
  }
}

private struct QuickTextHelpRow: View {
  let title: String
  let detail: String

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(title)
        .font(.subheadline.weight(.semibold))
      Text(detail)
        .font(.caption)
        .foregroundColor(.secondary)
    }
    .padding(.vertical, 4)
  }
}

private struct QuickTextEditorView: View {
  @Environment(\.dismiss) private var dismiss
  @State private var draft: QuickTextEntry
  let onSave: (QuickTextEntry) -> Void

  init(entry: QuickTextEntry, onSave: @escaping (QuickTextEntry) -> Void) {
    self._draft = State(initialValue: entry)
    self.onSave = onSave
  }

  var body: some View {
    NavigationView {
      Form {
        Section("内容") {
          TextField("显示名，例如：我的邮箱", text: $draft.title)
          TextField("触发码，例如：yx", text: $draft.trigger)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled(true)
          TextField("完整文本，例如：name@example.com", text: $draft.content)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled(true)
            .keyboardType(.emailAddress)
        }

        Section("可选项") {
          Toggle("启用此条", isOn: $draft.isEnabled)
          Toggle("候选栏显示", isOn: $draft.showInCandidates)
          Toggle("允许按键/滑动直插", isOn: $draft.allowDirectInsert)
        }

        Section {
          Text("隐私提示：候选栏只显示显示名，不直接展示完整内容；真正上屏的是完整文本。")
            .font(.caption)
            .foregroundColor(.secondary)
        }
      }
      .navigationTitle(draft.content.isEmpty ? "添加快捷输入" : "编辑快捷输入")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .navigationBarLeading) {
          Button("取消") {
            dismiss()
          }
        }
        ToolbarItem(placement: .navigationBarTrailing) {
          Button("保存") {
            onSave(draft)
            dismiss()
          }
          .disabled(!canSave)
        }
      }
    }
  }

  private var canSave: Bool {
    !draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      && !draft.trigger.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      && !draft.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }
}
