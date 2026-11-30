import Foundation
import SwiftData
import Testing
@testable import DatabaseKit

extension DatabaseKitTests {

    // MARK: - Persistence and reset

    @Suite("persistence and reset")
    struct Persistence {
        let parent = DatabaseKitTests()

        @Test("a persistent store keeps data across database instances, creating missing folders")
        func survivesReopen() async throws {
            // Given
            let directory = try makeTemporaryDirectory()
            defer { try? FileManager.default.removeItem(at: directory) }
            let url = directory.appendingPathComponent("nested/folder/db.store")
            try await parent.makeSUT(config: .persistent(url: url)).write { context in
                context.insert(NoteRecord(title: "kept"))
            }

            // When
            let reopened = try parent.makeSUT(config: .persistent(url: url))

            // Then
            #expect(try await storedTitles(in: reopened) == ["kept"])
        }

        @Test("in-memory databases do not share data")
        func inMemoryIsolation() async throws {
            // Given
            let first = try parent.makeSUT()
            let second = try parent.makeSUT()

            // When
            try await first.write { context in context.insert(NoteRecord(title: "only in first")) }

            // Then
            #expect(try await storedTitles(in: second).isEmpty)
        }

        @Test("reset deletes every model and leaves the database usable", arguments: [false, true])
        func reset(persistent: Bool) async throws {
            // Given
            let directory = try makeTemporaryDirectory()
            defer { try? FileManager.default.removeItem(at: directory) }
            let config: DatabaseConfig = persistent
                ? .persistent(url: directory.appendingPathComponent("db.store"))
                : .inMemory
            let sut = try parent.makeSUT(config: config)
            try await sut.write { context in context.insert(NoteRecord(title: "old")) }

            // When
            try await sut.resetAndDeleteStore()

            // Then
            #expect(try await storedTitles(in: sut).isEmpty)
            try await sut.write { context in context.insert(NoteRecord(title: "new")) }
            #expect(try await storedTitles(in: sut) == ["new"])
        }

        @Test("persistent stores sync nothing unless asked")
        func syncDefaultsToNone() {
            // Given
            let url = URL(fileURLWithPath: "/tmp/db.store")

            // When / Then
            #expect(DatabaseConfig.persistent(url: url) == .persistent(url: url, sync: .none))
        }
    }

    // MARK: - Identifiers

    @Suite("identifiers")
    struct Identifiers {
        let parent = DatabaseKitTests()

        // `write` saves after its block returns, so an id read inside its block is temporary
        // and stops resolving after the save (confirmed: `.notFound`). `writeReturningID`
        // reads the id after the save instead.
        @Test("writeReturningID returns a permanent id for the inserted model", arguments: [false, true])
        func idFromInsertingWrite(persistent: Bool) async throws {
            // Given
            let directory = try makeTemporaryDirectory()
            defer { try? FileManager.default.removeItem(at: directory) }
            let config: DatabaseConfig = persistent
                ? .persistent(url: directory.appendingPathComponent("db.store"))
                : .inMemory
            let sut = try parent.makeSUT(config: config)

            // When
            let id = try await sut.writeReturningID { context in
                let note = NoteRecord(title: "new")
                context.insert(note)
                return note
            }

            // Then
            let title = try await sut.read { context in
                try context.model(NoteRecord.self, id: id).title
            }
            #expect(title == "new")
        }
    }

    // MARK: - changes()

    @Suite("changes", .timeLimit(.minutes(1)))
    struct Changes {
        let parent = DatabaseKitTests()

        @Test("emits after a write that saved changes")
        func emitsAfterWrite() async throws {
            // Given
            let sut = try parent.makeSUT()
            var changes = await sut.changes().makeAsyncIterator()

            // When
            try await sut.write { context in context.insert(NoteRecord(title: "a")) }

            // Then
            let change: Void? = await changes.next()
            #expect(change != nil)
        }

        @Test("every caller gets its own stream")
        func multipleReaders() async throws {
            // Given
            let sut = try parent.makeSUT()
            var first = await sut.changes().makeAsyncIterator()
            var second = await sut.changes().makeAsyncIterator()

            // When
            try await sut.write { context in context.insert(NoteRecord(title: "a")) }

            // Then
            let a: Void? = await first.next()
            let b: Void? = await second.next()
            #expect(a != nil && b != nil)
        }

        @Test("emits after reset")
        func emitsAfterReset() async throws {
            // Given
            let sut = try parent.makeSUT()
            try await sut.write { context in context.insert(NoteRecord(title: "a")) }
            var changes = await sut.changes().makeAsyncIterator()

            // When
            try await sut.resetAndDeleteStore()

            // Then
            let change: Void? = await changes.next()
            #expect(change != nil)
        }
    }
}
