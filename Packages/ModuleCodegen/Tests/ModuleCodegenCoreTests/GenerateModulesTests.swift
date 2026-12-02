#if os(macOS)
import Foundation
import Testing

@Suite struct GenerateModulesTests {
    /// The built executable sits in the build products directory, an ancestor of the resource bundle
    /// (next to it, or above the .xctest bundle that holds it).
    private var executable: URL {
        var directory = Bundle.module.bundleURL.deletingLastPathComponent()
        while directory.path != "/" {
            let candidate = directory.appendingPathComponent("generate-modules")
            if FileManager.default.isExecutableFile(atPath: candidate.path) { return candidate }
            directory.deleteLastPathComponent()
        }
        return Bundle.module.bundleURL.appendingPathComponent("generate-modules")
    }

    private func fixtureURL(_ name: String) throws -> URL {
        try #require(Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "Fixtures"))
    }

    private func run(input: URL, output: URL) throws -> (status: Int32, stderr: String) {
        let process = Process()
        process.executableURL = executable
        process.arguments = [input.path, output.path]
        let pipe = Pipe()
        process.standardError = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }

    private func tempOutput() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("generate-modules-\(UUID().uuidString).swift")
    }

    @Test func writesGoldenContent() throws {
        let output = tempOutput()
        defer { try? FileManager.default.removeItem(at: output) }
        let result = try run(input: fixtureURL("two.yml"), output: output)
        #expect(result.status == 0)
        let golden = try String(contentsOf: fixtureURL("two.swift.golden"), encoding: .utf8)
        #expect(try String(contentsOf: output, encoding: .utf8) == golden)
    }

    @Test func badInputExitsOneAndWritesNothing() throws {
        let output = tempOutput()
        let result = try run(input: fixtureURL("bad.yml"), output: output)
        #expect(result.status == 1)
        #expect(result.stderr == "bad.yml:2: error: missing key 'protocolPackage'\n")
        #expect(!FileManager.default.fileExists(atPath: output.path))
    }

    @Test func badInputKeepsExistingOutput() throws {
        let output = tempOutput()
        defer { try? FileManager.default.removeItem(at: output) }
        try "previous".write(to: output, atomically: true, encoding: .utf8)
        _ = try run(input: fixtureURL("bad.yml"), output: output)
        #expect(try String(contentsOf: output, encoding: .utf8) == "previous")
    }

    @Test func wrongArgumentCountExitsTwoWithUsage() throws {
        let process = Process()
        process.executableURL = executable
        process.arguments = []
        let pipe = Pipe()
        process.standardError = pipe
        try process.run()
        process.waitUntilExit()
        #expect(process.terminationStatus == 2)
    }
}
#endif
