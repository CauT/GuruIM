import Darwin
import Foundation
import HamsterKit
import XCTest

final class FeatureImpactPerformanceTests: XCTestCase {
  private var checksum = 0

  func testStartupCollectionServiceImpact() {
    guard HamsterConstants.isKeyboardStartupCollectionWorkEnabled else {
      print("PERF_FEATURE_SKIP feature_startup_collection_services skipped=featureGateOff")
      return
    }

    let clipboard = ClipboardMonitorService.shared
    clipboard.isEnabled = false
    GURUPrivacyService.shared.isCollectionEnabled = true

    measureFeature(
      "feature_startup_collection_services",
      iterations: 300
    ) {
      clipboard.refreshSourceAppMetadata()
      clipboard.checkAndRecord()
      checksum &+= ClipboardSourceAppService.shared.pendingSourceAppName()?.count ?? 0
      checksum &+= AutoInsightService.shared.shouldRun ? 1 : 0
      checksum &+= SmartFreqService.shared.shouldRun ? 1 : 0
    }
  }

  func testTypingCorrectionEnabledSaveCallImpact() {
    guard HamsterConstants.isTypingCorrectionCollectionEnabled else {
      print("PERF_FEATURE_SKIP feature_typing_correction_enabled_save_call skipped=featureGateOff")
      return
    }

    let record = TypingCorrectionRecord(
      durationMs: 180,
      appContext: "perf-feature-impact",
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
      service.isEnabled = HamsterConstants.isTypingCorrectionCollectionEnabledByDefault
      service.clearAll()
    }

    measureFeature(
      "feature_typing_correction_enabled_save_call",
      iterations: 3_000
    ) {
      service.save(record)
    }
  }

  override func tearDown() {
    XCTAssertGreaterThanOrEqual(checksum, 0)
    super.tearDown()
  }

  private func measureFeature(
    _ name: String,
    iterations: Int,
    warmup: Int = 50,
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

    print(String(format: "PERF_FEATURE %@ clock=threadCPU iterations=%d meanMs=%.4f p50Ms=%.4f p95Ms=%.4f p99Ms=%.4f maxMs=%.4f", name, iterations, mean, p50, p95, p99, maxValue))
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
