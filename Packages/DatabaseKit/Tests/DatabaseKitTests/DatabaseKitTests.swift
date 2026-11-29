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
}
