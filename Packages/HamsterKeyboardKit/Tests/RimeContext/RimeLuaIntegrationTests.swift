import Foundation
import Darwin
import RimeKit
import XCTest

final class RimeLuaIntegrationTests: XCTestCase {
  func testLuaTranslatorWorksAcrossEngineRestarts() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { Rime.shared.shutdown(); try? FileManager.default.removeItem(at: directory) }
    try """
    config_version: '1'
    schema_list:
      - schema: lua_probe
    """.write(to: directory.appendingPathComponent("default.yaml"), atomically: true, encoding: .utf8)
    try """
    schema:
      schema_id: lua_probe
      name: Lua Probe
      version: '1'
    engine:
      processors: [lua_processor@probe_processor, speller, selector, express_editor]
      segmentors: [abc_segmentor]
      translators: [lua_translator@probe]
      filters: [lua_filter@probe_filter]
    speller:
      alphabet: abc
    """.write(to: directory.appendingPathComponent("lua_probe.schema.yaml"), atomically: true, encoding: .utf8)
    try """
    function probe_processor(key, env)
      env.engine.context:set_property("probe_processor", "processor-and-filter-ok")
      return 2
    end
    function probe(input, seg)
      if input == "a" then
        yield(Candidate("lua", seg.start, seg._end, "Lua works", ""))
      end
    end
    function probe_filter(translation, env)
      for candidate in translation:iter() do
        candidate.comment = env.engine.context:get_property("probe_processor")
        yield(candidate)
      end
    end
    """.write(to: directory.appendingPathComponent("rime.lua"), atomically: true, encoding: .utf8)

    var samples: [Double] = []
    for iteration in 0..<3 {
      let traits = Rime.createTraits(sharedSupportDir: directory.path, userDataDir: directory.path)
      Rime.shared.start(traits, maintenance: iteration == 0, fullCheck: true)
      Rime.shared.createSession()
      XCTAssertTrue(Rime.shared.setSchema("lua_probe"))
      for _ in 0..<100 {
        Rime.shared.cleanComposition()
        let start = cpuNanoseconds()
        _ = Rime.shared.inputKey("a")
        let candidates = Rime.shared.candidateList()
        samples.append(Double(cpuNanoseconds() - start) / 1_000_000)
        XCTAssertTrue(candidates.contains {
          $0.text == "Lua works" && $0.comment == "processor-and-filter-ok"
        }, "Lua components missing on restart \(iteration)")
      }
      Rime.shared.shutdown()
    }
    samples.sort()
    let p95 = samples[Int(Double(samples.count - 1) * 0.95)]
    let p99 = samples[Int(Double(samples.count - 1) * 0.99)]
    print("RIME_LUA_PROBE clock=threadCPU samples=\(samples.count) p95Ms=\(p95) p99Ms=\(p99)")
    XCTAssertLessThanOrEqual(p95, 5, "Lua fixture typing p95 exceeded 5 ms")
    XCTAssertLessThanOrEqual(p99, 10, "Lua fixture typing p99 exceeded 10 ms")
  }

  private func cpuNanoseconds() -> UInt64 {
    var value = timespec()
    clock_gettime(CLOCK_THREAD_CPUTIME_ID, &value)
    return UInt64(value.tv_sec) * 1_000_000_000 + UInt64(value.tv_nsec)
  }
}
