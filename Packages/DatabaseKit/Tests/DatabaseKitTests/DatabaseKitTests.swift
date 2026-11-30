import Foundation
import SwiftData
import Testing
@testable import DatabaseKit

@Suite("DatabaseKit Tests")
struct DatabaseKitTests {

    // MARK: - SUT Factory

    func makeSUT(config: DatabaseConfig = .inMemory) throws -> Database {
        try Database(config: config, model: DatabaseModel(models: [NoteRecord.self]))
    }

    // MARK: - read / write

    @Suite("read and write")
    struct ReadWrite {
        let parent = DatabaseKitTests()

        @Test("a write is visible to a later read")
        func writeThenRead() async throws {
            // Given
            let sut = try parent.makeSUT()

            // When
            try await sut.write { context in
                context.insert(NoteRecord(title: "b"))
                context.insert(NoteRecord(title: "a"))
            }

            // Then
            #expect(try await storedTitles(in: sut) == ["a", "b"])
        }

        @Test("write returns the block's value")
        func writeReturnsValue() async throws {
            // Given
            let sut = try parent.makeSUT()

            // When
            let result = try await sut.write { context in
                context.insert(NoteRecord(title: "a"))
                return 42
            }

            // Then
            #expect(result == 42)
        }

        @Test("fetchCount counts matching models")
        func fetchCount() async throws {
            // Given
            let sut = try parent.makeSUT()
            try await sut.write { context in
                for title in ["a", "b", "c"] { context.insert(NoteRecord(title: title)) }
            }

            // When
            let count = try await sut.read { context in
                try context.fetchCount(FetchDescriptor<NoteRecord>(predicate: #Predicate { $0.title != "b" }))
            }

            // Then
            #expect(count == 2)
        }

        @Test("an id read back after a write resolves in a later write")
        func modelByID() async throws {
            // Given
            let sut = try parent.makeSUT()
            try await sut.write { context in context.insert(NoteRecord(title: "a")) }
            let id = try await sut.read { context in
                try #require(try context.fetch(FetchDescriptor<NoteRecord>()).first).persistentModelID
            }

            // When
            try await sut.write { context in
                try context.model(NoteRecord.self, id: id).title = "renamed"
            }

            // Then
            #expect(try await storedTitles(in: sut) == ["renamed"])
        }

        @Test("delete removes the model")
        func delete() async throws {
            // Given
            let sut = try parent.makeSUT()
            try await sut.write { context in
                context.insert(NoteRecord(title: "keep"))
                context.insert(NoteRecord(title: "drop"))
            }

            // When
            try await sut.write { context in
                let drop = try context.fetch(FetchDescriptor<NoteRecord>(predicate: #Predicate { $0.title == "drop" }))
                for note in drop { context.delete(note) }
            }

            // Then
            #expect(try await storedTitles(in: sut) == ["keep"])
        }
    }

    // MARK: - Concurrency

    @Suite("concurrency")
    struct Concurrency {
        let parent = DatabaseKitTests()

        @Test("many databases can be created at the same time")
        func concurrentCreation() async throws {
            // Given
            let directory = try makeTemporaryDirectory()
            defer { try? FileManager.default.removeItem(at: directory) }
            let parent = parent

            // When: in-memory and on-disk databases are opened and used in parallel
            let titles = try await withThrowingTaskGroup(of: [String].self) { group in
                for index in 0..<40 {
                    group.addTask {
                        let config: DatabaseConfig = index.isMultiple(of: 2)
                            ? .inMemory
                            : .persistent(url: directory.appendingPathComponent("db-\(index).store"))
                        let sut = try parent.makeSUT(config: config)
                        try await sut.write { context in context.insert(NoteRecord(title: "\(index)")) }
                        return try await storedTitles(in: sut)
                    }
                }
                return try await group.reduce(into: []) { $0.append($1) }
            }

            // Then: every database saw exactly its own write
            #expect(titles.count == 40)
            #expect(titles.allSatisfy { $0.count == 1 })
        }
    }
}
