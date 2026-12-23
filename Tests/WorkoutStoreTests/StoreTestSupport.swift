import Foundation
import GRDB

/// Temporary on-disk GRDB database for store tests. Removed on deinit.
final class TemporaryStoreDatabase {
  let directory: URL
  let writer: DatabaseQueue

  init() throws {
    directory = FileManager.default.temporaryDirectory
      .appendingPathComponent("workout-store-tests-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    writer = try DatabaseQueue(path: directory.appendingPathComponent("workout.sqlite").path)
  }

  deinit {
    try? FileManager.default.removeItem(at: directory)
  }
}
