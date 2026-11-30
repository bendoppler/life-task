import Foundation
import SwiftData
@testable import DatabaseKit

// MARK: - Fixture model

@Model
final class NoteRecord {
    var title: String = ""

    init(title: String) {
        self.title = title
    }
}

// MARK: - Test helpers

enum TestError: Error {
    case forced
}

/// Sorted titles of every stored note, read through the database under test.
func storedTitles(in database: Database) async throws(DatabaseError) -> [String] {
    try await database.read { context in
        try context.fetch(FetchDescriptor<NoteRecord>(sortBy: [SortDescriptor(\.title)])).map(\.title)
    }
}

/// A fresh directory under the system temp folder, removed by the caller.
func makeTemporaryDirectory() throws -> URL {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("DatabaseKitTests-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

extension DatabaseError {
    /// The case without its associated reason, so tests can match on it.
    var kind: String {
        switch self {
        case .storeLoadFailed: "storeLoadFailed"
        case .notFound: "notFound"
        case .fetchFailed: "fetchFailed"
        case .saveFailed: "saveFailed"
        case .operationFailed: "operationFailed"
        case .deleteFailed: "deleteFailed"
        }
    }
}
