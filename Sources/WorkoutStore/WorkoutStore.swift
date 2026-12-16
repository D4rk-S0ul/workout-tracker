import Foundation
import GRDB
import WorkoutCore

/// Persistence layer. Repositories sit behind protocols so the GRDB/SQLite
/// backend can be swapped, and migrations are versioned from day one so logs are
/// never lost on a schema change (spec §7.3).
public struct WorkoutStore {
    public let writer: DatabaseWriter

    public init(writer: DatabaseWriter) {
        self.writer = writer
    }

    /// Applies the versioned migrations in order. Empty at stage 0; later steps
    /// register migrations here. Never rewrites an applied migration.
    @discardableResult
    public func runMigrations() throws -> Bool {
        var migrator = DatabaseMigrator()
        try migrator.migrate(writer)
        return true
    }
}
