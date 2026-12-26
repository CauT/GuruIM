import Foundation
import Darwin
@testable import HamsterKit
import XCTest

final class KeyboardHotPathPerformanceTests: XCTestCase {
  private var checksum = 0

  func testDisabledDiagnosticLoggingStaysUnderBudget() {
    let defaults = UserDefaults(suiteName: "DiagnosticLogPerformanceTests")!
    defaults.removePersistentDomain(forName: "DiagnosticLogPerformanceTests")
    defer { defaults.removePersistentDomain(forName: "DiagnosticLogPerformanceTests") }
    let service = LogService(fileURL: nil, defaults: defaults)
    assertHotPath(
      "diagnostic_log_disabled",
      iterations: 5_000,
      p95LimitMs: 0.08,
      p99LimitMs: 0.20,
      slowSampleLimitMs: 2.0
    ) {
      service.log("disabled native warning", level: .warn, tag: "RIME")
    }
  }

  func testTypingCorrectionSaveStaysUnderBudget() {
    let record = TypingCorrectionRecord(
      durationMs: 180,
      appContext: "perf-gate",
      keyboardType: "chinese",
      inputSchemaId: "double_pinyin_flypy",
      composingTextBeforeSelection: "xiang",
      selectedCandidateText: "想",
      selectedCandidateIndex: 0,
      deleteCount: 1,
      retypeCount: 1,
      operationTrace: ["input:x", "input:i", "delete:i", "input:i", "select:想"]
    )
    let service = TypingCorrectionService.shared
    service.isEnabled = true
    defer {
      service.clearAll()
    }

    assertHotPath(
      "typing_correction_save",
      iterations: 5_000,
      p95LimitMs: 0.08,
      p99LimitMs: 0.20,
      slowSampleLimitMs: 2.0
    ) {
      service.save(record)
    }
  }

  func testT9PrefixLookupStaysUnderBudget() {
    let prefixes = ["54", "546", "946", "742", "744", "999", "2", "7"]
    var index = 0

    assertHotPath(
      "t9_prefix_lookup",
      iterations: 3_000,
      p95LimitMs: 0.25,
      p99LimitMs: 0.80,
      slowSampleLimitMs: 6.0
    ) {
      let prefix = prefixes[index % prefixes.count]
      let result = t9PinyinTrie.collections(startingWith: prefix)
      checksum &+= result.count
      index &+= 1
    }
  }

  override func tearDown() {
    // Keep optimizer and debug builds from dropping hot-path work.
    XCTAssertGreaterThanOrEqual(checksum, 0)
    super.tearDown()
  }

  private func assertHotPath(
    _ name: String,
    iterations: Int,
    warmup: Int = 100,
    p95LimitMs: Double,
    p99LimitMs: Double,
    slowSampleLimitMs: Double,
    slowSampleRatioLimit: Double = 0.002,
    file: StaticString = #filePath,
    line: UInt = #line,
    _ body: () -> Void
  ) {
    for _ in 0 ..< warmup {
      autoreleasepool(invoking: body)
    }

    var samples = [Double]()
    samples.reserveCapacity(iterations)
    for _ in 0 ..< iterations {
      autoreleasepool {
        let start = threadCPUTimeNanoseconds()
        body()
        samples.append(Double(threadCPUTimeNanoseconds() - start) / 1_000_000)
      }
    }

    let sorted = samples.sorted()
    let p50 = percentile(sorted, 0.50)
    let p95 = percentile(sorted, 0.95)
    let p99 = percentile(sorted, 0.99)
    let maxValue = sorted.last ?? 0
    let mean = samples.reduce(0, +) / Double(max(samples.count, 1))
    let slowSamples = samples.filter { $0 > slowSampleLimitMs }.count
    let slowSampleRatio = Double(slowSamples) / Double(max(samples.count, 1))

    print(String(format: "PERF_GATE %@ clock=threadCPU iterations=%d meanMs=%.4f p50Ms=%.4f p95Ms=%.4f p99Ms=%.4f maxMs=%.4f slowSamples=%d slowRatio=%.5f p95LimitMs=%.4f p99LimitMs=%.4f slowLimitMs=%.4f slowRatioLimit=%.5f", name, iterations, mean, p50, p95, p99, maxValue, slowSamples, slowSampleRatio, p95LimitMs, p99LimitMs, slowSampleLimitMs, slowSampleRatioLimit))

    XCTAssertLessThanOrEqual(p95, p95LimitMs, "\(name) p95 exceeded budget", file: file, line: line)
    XCTAssertLessThanOrEqual(p99, p99LimitMs, "\(name) p99 exceeded budget", file: file, line: line)
    XCTAssertLessThanOrEqual(slowSampleRatio, slowSampleRatioLimit, "\(name) slow sample ratio exceeded budget", file: file, line: line)
  }

  private func percentile(_ sorted: [Double], _ percentile: Double) -> Double {
    guard !sorted.isEmpty else { return 0 }
    let index = min(sorted.count - 1, max(0, Int(Double(sorted.count - 1) * percentile)))
    return sorted[index]
  }

  private func threadCPUTimeNanoseconds() -> UInt64 {
    var value = timespec()
    clock_gettime(CLOCK_THREAD_CPUTIME_ID, &value)
    return UInt64(value.tv_sec) * 1_000_000_000 + UInt64(value.tv_nsec)
  }
}
