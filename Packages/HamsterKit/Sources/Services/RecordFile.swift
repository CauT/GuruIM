import Foundation

enum RecordFile {
  private struct Identity: Decodable { let id: UUID }

  // The keyboard and host share files, not their serial dispatch queues.
  private static func write(_ url: URL, _ body: (URL) throws -> Void) throws {
    var coordinationError: NSError?
    var result: Result<Void, Error>?
    NSFileCoordinator().coordinate(writingItemAt: url, options: [], error: &coordinationError) { target in
      result = Result { try body(target) }
    }
    if let coordinationError { throw coordinationError }
    try result?.get()
  }

  static func append(_ record: Data, to url: URL) throws {
    try write(url) { target in
      var line = record
      line.append(10)
      guard FileManager.default.fileExists(atPath: target.path) else {
        try line.write(to: target, options: .atomic)
        return
      }
      let file = try FileHandle(forUpdating: target)
      defer { try? file.close() }
      let end = try file.seekToEnd()
      if end > 0 {
        // Older builds rewrote the last record without a newline on deletion.
        try file.seek(toOffset: end - 1)
        if try file.read(upToCount: 1)?.first != 10 { line.insert(10, at: 0) }
        try file.seek(toOffset: end)
      }
      try file.write(contentsOf: line)
    }
  }

  static func delete(_ id: UUID, from url: URL) throws {
    try write(url) { target in
      let data = try Data(contentsOf: target)
      let decoder = JSONDecoder()
      var remaining = Data()
      for line in data.split(separator: 10) {
        // Preserve unrecognized records, including fields from newer versions.
        if (try? decoder.decode(Identity.self, from: line))?.id == id { continue }
        remaining.append(line)
        remaining.append(10)
      }
      if remaining.isEmpty {
        try FileManager.default.removeItem(at: target)
      } else {
        try remaining.write(to: target, options: .atomic)
      }
    }
  }

  static func removeDay(at url: URL) throws {
    try write(url) { try FileManager.default.removeItem(at: $0) }
  }

  static func merge(_ local: Data, into url: URL) throws {
    try write(url) { target in
      let existing = FileManager.default.fileExists(atPath: target.path) ? try Data(contentsOf: target) : Data()
      let decoder = JSONDecoder()
      var ids = Set<UUID>()
      var result = Data()
      for source in [existing, local] {
        for line in source.split(separator: 10) {
          let id = try decoder.decode(Identity.self, from: line).id
          guard ids.insert(id).inserted else { continue }
          result.append(line)
          result.append(10)
        }
      }
      if result != existing { try result.write(to: target, options: .atomic) }
    }
  }
}
