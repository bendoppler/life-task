import Foundation
import SwiftData
import Testing
@testable import DatabaseKit

extension DatabaseKitTests {

    // MARK: - Errors and rollback

    @Suite("errors and rollback")
    struct Errors {
        let parent = DatabaseKitTests()

        @Test("a throwing write is rolled back and reported as operationFailed")
        func writeRollback() async throws {
            // Given
            let sut = try parent.makeSUT()

            // When
            let error = await #expect(throws: DatabaseError.self) {
                try await sut.write { context in
                    context.insert(NoteRecord(title: "never saved"))
                    throw TestError.forced
                }
            }

            // Then
            #expect(error?.kind == "operationFailed")
            #expect(try await storedTitles(in: sut).isEmpty)
        }

        @Test("a throwing read is reported as operationFailed")
        func readFailure() async throws {
            // Given
            let sut = try parent.makeSUT()

            // When
            let error = await #expect(throws: DatabaseError.self) {
                try await sut.read { _ -> Int in throw TestError.forced }
            }

            // Then
            #expect(error?.kind == "operationFailed")
        }

        @Test("a DatabaseError thrown by a block passes through unchanged")
        func databaseErrorPassesThrough() async throws {
            // Given
            let sut = try parent.makeSUT()

            // When / Then
            await #expect(throws: DatabaseError.notFound) {
                try await sut.write { _ in throw DatabaseError.notFound }
            }
        }

        @Test("looking up a deleted model throws notFound")
        func deletedModelNotFound() async throws {
            // Given
            let sut = try parent.makeSUT()
            try await sut.write { context in context.insert(NoteRecord(title: "a")) }
            let id = try await sut.read { context in
                try #require(try context.fetch(FetchDescriptor<NoteRecord>()).first).persistentModelID
            }
            try await sut.write { context in
                try context.delete(context.model(NoteRecord.self, id: id))
            }

            // When / Then
            await #expect(throws: DatabaseError.notFound) {
                try await sut.read { context in _ = try context.model(NoteRecord.self, id: id) }
            }
        }

        @Test("a store that cannot be created throws storeLoadFailed")
        func storeLoadFailed() throws {
            // Given: the store's parent "directory" is a regular file
            let directory = try makeTemporaryDirectory()
            defer { try? FileManager.default.removeItem(at: directory) }
            let blocker = directory.appendingPathComponent("not-a-directory")
            try Data("x".utf8).write(to: blocker)

            // When
            let error = #expect(throws: DatabaseError.self) {
                _ = try parent.makeSUT(config: .persistent(url: blocker.appendingPathComponent("db.store")))
            }

            // Then
            #expect(error?.kind == "storeLoadFailed")
        }
    }
}
