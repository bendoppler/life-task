import AlphaProtocol
import BetaProtocol
import ModuleBridge
import Testing
@testable import FixtureApp

@MainActor
@Suite struct GeneratedCheckTests {
    /// A fresh engine per test, so no state is shared through `ModuleStream.shared`.
    private func openedEngine() -> ModuleStreamEngine<Modules, AppSession> {
        let engine = ModuleStreamEngine<Modules, AppSession>(bootstrap: ModuleRegistration.bootstrap)
        engine.open()
        return engine
    }

    @Test func bothModulesLoadAndConnect() {
        let modules = openedEngine().modules
        #expect(modules.alpha.didLoad)
        #expect(modules.beta.didLoad)
    }

    @Test func sessionReachesTheSessionModule() {
        let engine = openedEngine()
        engine.beginSession(.unlocked)
        #expect(engine.modules.beta.sessionNames == ["unlocked"])
        #expect(engine.currentSession?.rawValue == "unlocked")
    }

    @Test func generatedWrapperExposesTheSameSurface() {
        let stream = ModuleStream()
        stream.open()
        #expect(stream.modules.alpha.didLoad)
    }
}
