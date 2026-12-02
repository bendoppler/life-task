import Foundation
import Testing
@testable import ModuleCodegenCore

@Suite struct RendererTests {
    private func fixture(_ name: String, _ ext: String) throws -> String {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: ext, subdirectory: "Fixtures"))
        return try String(contentsOf: url, encoding: .utf8)
    }

    private func expectGolden(_ name: String) throws {
        let manifest = try ManifestParser.parse(fixture(name, "yml"))
        #expect(try Renderer.render(manifest) == fixture(name, "swift.golden"))
    }

    @Test func oneModule() throws { try expectGolden("one") }
    @Test func twoModulesShareOneProtocolPackageImport() throws { try expectGolden("two") }
    @Test func moduleDerivingBridgeCannotShadowTheParameter() throws { try expectGolden("bridge") }
    @Test func emptyManifest() throws { try expectGolden("empty") }

    @Test func duplicateDerivedNameThrowsAtSecondEntry() throws {
        let text = "modules:\n"
            + "  - protocol: A\n    module: VaultModule\n    package: P\n    protocolPackage: Q\n"
            + "  - protocol: B\n    module: Vault\n    package: P\n    protocolPackage: Q\n"
            + "sessions: []\n"
        let manifest = try ManifestParser.parse(text)
        do {
            _ = try Renderer.render(manifest)
            Issue.record("expected duplicate property name error")
        } catch {
            #expect(error == CodegenError(line: 6, message: "duplicate property name 'vault'"))
        }
    }

    @Test func keywordPropertyIsEscapedEverywhere() throws {
        let manifest = Manifest(
            modules: [ModuleEntry(protocolName: "P", module: "DefaultModule", package: "A", protocolPackage: "B", line: 2)],
            sessions: [])
        let out = try Renderer.render(manifest)
        #expect(out.contains("let `default`: any P"))
        #expect(out.contains("let `default` = DefaultModule()"))
        #expect(out.contains("Modules(`default`: `default`)"))
    }

    @Test func reservedPropertyNamesThrow() throws {
        let collides = "collides with a name used in the generated bootstrap"
        let cases: [(module: String, message: String)] = [
            ("ModuleBridgeModule", "property name 'moduleBridge' \(collides)"),
            ("vault", "property name 'vault' \(collides)"),
            ("SelfModule", "'self' cannot be used as a property name"),
            ("RawValue", "'rawValue' cannot be used as a property name"),
            ("InitModule", "'init' cannot be used as a property name"),
        ]
        for (module, message) in cases {
            let manifest = Manifest(
                modules: [ModuleEntry(protocolName: "P", module: module, package: "A", protocolPackage: "B", line: 4)],
                sessions: [])
            do {
                _ = try Renderer.render(manifest)
                Issue.record("expected error for \(module)")
            } catch {
                #expect(error == CodegenError(line: 4, message: message))
            }
        }
    }

    @Test func checkedInFixtureAppFileMatchesGeneratorOutput() throws {
        let app = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Fixtures/GeneratedCheck/Sources/FixtureApp")
        let manifest = try ManifestParser.parse(String(contentsOf: app.appendingPathComponent("modules.yml"), encoding: .utf8))
        let checkedIn = try String(contentsOf: app.appendingPathComponent("ModuleRegistration.generated.swift"), encoding: .utf8)
        #expect(try Renderer.render(manifest) == checkedIn)
    }

    @Test func emptySessionsForwardsBeginSessionWithoutUnreachableCode() throws {
        let out = try Renderer.render(Manifest(modules: [], sessions: []))
        #expect(out.contains("func beginSession(_ session: AppSession) {}"))
        #expect(!out.contains("engine.beginSession"))
    }
}
