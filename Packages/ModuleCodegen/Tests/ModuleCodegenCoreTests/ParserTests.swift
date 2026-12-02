import Foundation
import Testing
@testable import ModuleCodegenCore

@Suite struct ParserTests {
    private func item(proto: String = "VaultProviding", module: String = "VaultModule",
                      pkg: String = "VaultFeature", ppkg: String = "VaultAPI") -> String {
        "  - protocol: \(proto)\n    module: \(module)\n    package: \(pkg)\n    protocolPackage: \(ppkg)\n"
    }

    private func expectError(_ text: String, line: Int, _ message: String,
                             sourceLocation: SourceLocation = #_sourceLocation) {
        do {
            _ = try ManifestParser.parse(text)
            Issue.record("expected error '\(message)'", sourceLocation: sourceLocation)
        } catch {
            #expect(error == CodegenError(line: line, message: message), sourceLocation: sourceLocation)
        }
    }

    @Test func parsesFullManifestFixture() throws {
        let url = try #require(Bundle.module.url(forResource: "valid", withExtension: "yml", subdirectory: "Fixtures"))
        let manifest = try ManifestParser.parse(String(contentsOf: url, encoding: .utf8))
        #expect(manifest.modules == [
            ModuleEntry(protocolName: "VaultProviding", module: "VaultModule",
                        package: "VaultFeature", protocolPackage: "VaultAPI", line: 0),
            ModuleEntry(protocolName: "NotesProviding", module: "NotesModule",
                        package: "NotesFeature", protocolPackage: "NotesAPI", line: 0),
        ])
        #expect(manifest.modules.map(\.line) == [3, 8])
        #expect(manifest.sessions == ["AppSession", "GuestSession"])
    }

    @Test func emptyLists() throws {
        let manifest = try ManifestParser.parse("modules: []\nsessions: []\n")
        #expect(manifest == Manifest(modules: [], sessions: []))
    }

    @Test func commentsAndBlankLines() throws {
        let text = "# top\n\nmodules:   # trailing\n\n" + item() + "  # between\nsessions: []\n"
        let manifest = try ManifestParser.parse(text)
        #expect(manifest.modules.count == 1)
        #expect(manifest.modules[0].line == 5)
    }

    @Test func crlfAndTrailingSpaces() throws {
        let text = "modules:  \r\n  - protocol: A  \r\n    module: B\t\r\n    package: C \r\n    protocolPackage: D\r\nsessions:\r\n  - S  \r\n"
        let manifest = try ManifestParser.parse(text)
        #expect(manifest.modules == [ModuleEntry(protocolName: "A", module: "B", package: "C", protocolPackage: "D", line: 2)])
        #expect(manifest.sessions == ["S"])
    }

    @Test func unknownKey() {
        expectError("modules:\n  - protcol: A\n", line: 2, "unknown key 'protcol'")
        expectError("modules:\n" + item() + "    extra: X\n", line: 6, "unknown key 'extra'")
        expectError("things: []\n", line: 1, "unknown key 'things'")
    }

    @Test func missingKey() {
        let text = "modules:\n" + item() + "  - protocol: A\n    module: B\n    protocolPackage: D\n"
        expectError(text, line: 6, "missing key 'package'")
    }

    @Test func tabInIndentation() {
        expectError("modules:\n  - protocol: A\n\tmodule: B\n", line: 3, "tab used for indentation")
    }

    @Test func notAnIdentifier() {
        expectError("modules:\n" + item(proto: "1Vault"), line: 2, "'1Vault' is not a Swift identifier")
        expectError("modules:\n" + item(module: "Bad-Name"), line: 3, "'Bad-Name' is not a Swift identifier")
        expectError("sessions:\n  - 9Lives\n", line: 2, "'9Lives' is not a Swift identifier")
    }

    @Test func lonelyUnderscoreIsRejected() {
        expectError("modules:\n" + item(proto: "_"), line: 2, "'_' is not a Swift identifier")
        expectError("modules:\n" + item(pkg: "_"), line: 4, "'_' is not a Swift identifier")
        expectError("sessions:\n  - _\n", line: 2, "'_' is not a Swift identifier")
    }

    @Test func generatedTypeNamesAreRejected() {
        for name in ["Modules", "ModuleStream", "ModuleRegistration", "AppSession", "ModuleBridge"] {
            expectError("modules:\n" + item(proto: name), line: 2, "'\(name)' collides with a generated type")
            expectError("modules:\n" + item(module: name), line: 3, "'\(name)' collides with a generated type")
        }
    }

    @Test func duplicates() {
        expectError("modules:\n" + item() + item(proto: "Other"), line: 7, "duplicate module 'VaultModule'")
        expectError("modules:\n" + item() + item(module: "Other"), line: 6, "duplicate protocol 'VaultProviding'")
        expectError("sessions:\n  - A\n  - A\n", line: 3, "duplicate session 'A'")
    }

    @Test func missingTopLevelKeys() {
        expectError("", line: 1, "missing key 'modules'")
        expectError("sessions: []\n", line: 1, "missing key 'modules'")
        expectError("modules: []\n", line: 1, "missing key 'sessions'")
        expectError("modules: []\n\n# end\n", line: 3, "missing key 'sessions'")
        expectError("# only a comment\n", line: 1, "missing key 'modules'")
    }

    @Test func duplicateKeyInItem() {
        expectError("modules:\n" + item() + "    module: Again\n", line: 6, "duplicate key 'module'")
        expectError("modules: []\nmodules: []\n", line: 2, "duplicate key 'modules'")
    }

    @Test func unexpectedIndentation() {
        expectError("modules: []\n   x: 1\n", line: 2, "unexpected indentation")
        expectError("modules: []\n  - protocol: A\n", line: 2, "unexpected indentation")
        expectError("modules:\n    protocol: A\n", line: 2, "unexpected indentation")
    }

    @Test func expectedKeyValue() {
        expectError("modules\n", line: 1, "expected 'key: value'")
        expectError("modules:\n  - protocol\n", line: 2, "expected 'key: value'")
    }

    @Test func expectedListValue() {
        expectError("modules: nope\n", line: 1, "expected '[]' or a block list")
    }

    @Test func inlineCommentAfterItemValue() throws {
        let text = "modules:\n" + item(module: "VaultModule # note") + "sessions: []\n"
        let manifest = try ManifestParser.parse(text)
        #expect(manifest.modules.first?.module == "VaultModule")
    }

    @Test func unusableSessionNames() {
        for name in ["self", "Self", "rawValue", "init"] {
            expectError("modules: []\nsessions:\n  - \(name)\n", line: 3, "'\(name)' cannot be used as a session name")
        }
    }
}
