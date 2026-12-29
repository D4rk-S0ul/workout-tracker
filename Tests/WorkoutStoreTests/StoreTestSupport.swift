import Foundation
import GRDB

/// Scratch space for tests lives on disk under the home directory, never /tmp
/// (tmpfs is RAM on the 7.7 GiB dev host). Override with WORKOUT_TEST_SCRATCH.
enum TestScratch {
  static var root: URL {
    if let override = ProcessInfo.processInfo.environment["WORKOUT_TEST_SCRATCH"],
      !override.isEmpty
    {
      return URL(fileURLWithPath: override, isDirectory: true)
    }
    return FileManager.default.homeDirectoryForCurrentUser
      .appendingPathComponent(".cache", isDirectory: true)
      .appendingPathComponent("workout-tracker-tests", isDirectory: true)
  }

  static func makeRootDirectory() throws -> URL {
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    return root
  }

  static func makeDirectory(prefix: String) throws -> URL {
    let directory = root.appendingPathComponent(
      "\(prefix)-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
  }
}

/// Temporary on-disk GRDB database for store tests. Removed on deinit.
final class TemporaryStoreDatabase {
  let directory: URL
  let writer: DatabaseQueue

  init() throws {
    directory = try TestScratch.makeDirectory(prefix: "workout-store-tests")
    writer = try DatabaseQueue(path: directory.appendingPathComponent("workout.sqlite").path)
  }

  deinit {
    try? FileManager.default.removeItem(at: directory)
  }
}
