import HamsterKit
import SwiftUI
import UIKit

public class LogViewController: UIViewController {
  public override func viewDidLoad() {
    super.viewDidLoad()
    title = "调试日志"
    let hosting = UIHostingController(rootView: LogRootView())
    addChild(hosting)
    view.addSubview(hosting.view)
    hosting.view.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      hosting.view.topAnchor.constraint(equalTo: view.topAnchor),
      hosting.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      hosting.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      hosting.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
    ])
    hosting.didMove(toParent: self)
  }
}

// MARK: - SwiftUI View

struct LogRootView: View {
  @State private var entries: [String] = []
  @State private var showShareSheet = false
  @State private var copiedFeedback = false
  @State private var isLogEnabled = LogService.shared.isEnabled

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 12) {
        Toggle("开启日志记录", isOn: Binding(
          get: { isLogEnabled },
          set: { newValue in
            isLogEnabled = newValue
            LogService.shared.isEnabled = newValue
            if !newValue {
              reload()
            }
          }
        ))
        .toggleStyle(SwitchToggleStyle())

        Button(role: .destructive) {
          LogService.shared.clear { reload() }
        } label: {
          Label("清空", systemImage: "trash")
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
      }
      .padding(.horizontal, 12)
      .padding(.vertical, 8)
      .background(Color(.secondarySystemBackground))

      Group {
        if !isLogEnabled {
          VStack(spacing: 12) {
            Image(systemName: "switch.2")
              .font(.system(size: 42))
              .foregroundColor(.secondary)
            Text("日志记录已关闭")
              .font(.headline)
              .foregroundColor(.secondary)
            Text("打开后才记录应用日志与 RIME 警告、错误；最多保留 3 天、500 条、256 KB。")
              .font(.caption)
              .foregroundColor(.secondary)
              .multilineTextAlignment(.center)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if entries.isEmpty {
          VStack(spacing: 16) {
            Image(systemName: "text.magnifyingglass")
              .font(.system(size: 48))
              .foregroundColor(.secondary)
            Text("暂无日志")
              .font(.title3)
              .foregroundColor(.secondary)
            Text("开启后触发一次操作，日志会显示在这里。")
              .font(.caption)
              .foregroundColor(.secondary)
              .multilineTextAlignment(.center)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
          List(entries, id: \.self) { line in
            Text(line)
              .font(.system(.caption2, design: .monospaced))
              .foregroundColor(lineColor(line))
              .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 12))
              .textSelection(.enabled)
          }
          .listStyle(.plain)
        }
      }
    }
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItemGroup(placement: .navigationBarTrailing) {
        // 复制
        Button {
          UIPasteboard.general.string = LogService.shared.exportText()
          copiedFeedback = true
          DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copiedFeedback = false }
        } label: {
          Image(systemName: copiedFeedback ? "checkmark" : "doc.on.doc")
            .foregroundColor(copiedFeedback ? .green : .primary)
        }

        // 分享
        Button {
          showShareSheet = true
        } label: {
          Image(systemName: "square.and.arrow.up")
        }

        // 清除
        Button(role: .destructive) {
          LogService.shared.clear { reload() }
        } label: {
          Image(systemName: "trash")
        }
      }
    }
    .sheet(isPresented: $showShareSheet) {
      LogShareSheet(text: LogService.shared.exportText())
    }
    .onAppear {
      isLogEnabled = LogService.shared.isEnabled
      reload()
    }
  }

  private func reload() {
    entries = LogService.shared.entries()
  }

  private func lineColor(_ line: String) -> Color {
    if line.contains("[ERROR]") { return .red }
    if line.contains("[WARN]")  { return .orange }
    return .primary
  }
}

// MARK: - ShareSheet

private struct LogShareSheet: UIViewControllerRepresentable {
  let text: String
  func makeUIViewController(context: Context) -> UIActivityViewController {
    UIActivityViewController(activityItems: [text], applicationActivities: nil)
  }
  func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
