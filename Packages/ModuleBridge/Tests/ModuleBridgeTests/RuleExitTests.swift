import Testing
import FeatureModuleKit
import ModuleBridge

@MainActor
final class ConnectProvider: FeatureModule {
    func moduleDidConnect(context: ModuleContext) {
        context.provide(Settings.self, instance: Settings(theme: "x"))
    }
}

@MainActor
final class LoadReader: FeatureModule {
    func moduleDidLoad(context: ModuleContext) { _ = context.capability(Settings.self) }
}

@MainActor
final class SelfProvider: FeatureModule {
    func moduleDidLoad(context: ModuleContext) {
        context.provide(AnyObject.self, instance: self)
    }
}

@MainActor protocol Unimplemented {}

struct RuleExitTests {
    @Test("registering the same protocol twice exits")
    func duplicateRegister() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let bridge = ModuleBridge()
                bridge.register(AlphaProviding.self, module: SpyModule(name: "A", log: CallLog()))
                bridge.register(AlphaProviding.self, module: SpyModule(name: "B", log: CallLog()))
            }
        }
    }

    @Test("registering a module that does not conform to the protocol exits")
    func nonConformingModule() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let bridge = ModuleBridge()
                bridge.register(Unimplemented.self, module: SpyModule(name: "A", log: CallLog()))
            }
        }
    }

    @Test("register after bootstrap exits")
    func registerAfterBootstrap() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let bridge = ModuleBridge()
                bridge.bootstrap()
                bridge.register(AlphaProviding.self, module: SpyModule(name: "A", log: CallLog()))
            }
        }
    }

    @Test("bootstrap twice exits")
    func bootstrapTwice() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let bridge = ModuleBridge()
                bridge.bootstrap()
                bridge.bootstrap()
            }
        }
    }

    @Test("a scene call before bootstrap exits")
    func sceneBeforeBootstrap() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                ModuleBridge().sceneDidBecomeActive()
            }
        }
    }

    @Test("providing the same type twice exits")
    func duplicateProvide() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let bridge = ModuleBridge()
                bridge.provide(Settings.self, instance: Settings(theme: "a"))
                bridge.provide(Settings.self, instance: Settings(theme: "b"))
            }
        }
    }

    @Test("capability of a missing type exits")
    func missingCapability() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run { _ = ModuleBridge().capability(Settings.self) }
        }
    }

    @Test("a module providing in moduleDidConnect exits")
    func provideInConnect() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let bridge = ModuleBridge()
                bridge.register(ConnectProvider.self, module: ConnectProvider())
                bridge.bootstrap()
            }
        }
    }

    @Test("the App providing after bootstrap exits")
    func appProvideAfterBootstrap() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let bridge = ModuleBridge()
                bridge.bootstrap()
                bridge.provide(Settings.self, instance: Settings(theme: "a"))
            }
        }
    }

    @Test("a module reading a capability in moduleDidLoad exits")
    func capabilityInLoad() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let bridge = ModuleBridge()
                bridge.provide(Settings.self, instance: Settings(theme: "a"))
                bridge.register(LoadReader.self, module: LoadReader())
                bridge.bootstrap()
            }
        }
    }

    @Test("providing with a registered feature protocol as key exits")
    func protocolKeyBackDoor() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let bridge = ModuleBridge()
                bridge.register(AlphaProviding.self, module: SpyModule(name: "A", log: CallLog()))
                bridge.provide(AlphaProviding.self, instance: SpyModule(name: "B", log: CallLog()))
            }
        }
    }

    @Test("providing a registered module as the instance exits")
    func moduleInstanceBackDoor() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let bridge = ModuleBridge()
                let module = SpyModule(name: "A", log: CallLog())
                bridge.register(AlphaProviding.self, module: module)
                bridge.provide(AnyObject.self, instance: module)
            }
        }
    }

    @Test("a module providing its own instance in moduleDidLoad exits")
    func moduleSelfProvide() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let bridge = ModuleBridge()
                bridge.register(SelfProvider.self, module: SelfProvider())
                bridge.bootstrap()
            }
        }
    }

    @Test("a session call before bootstrap exits")
    func sessionBeforeBootstrap() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                ModuleBridge().beginSession(TestSession.unlocked)
            }
        }
    }

    @Test("beginSession while a session is active exits")
    func beginWhileActive() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let bridge = ModuleBridge()
                bridge.bootstrap()
                bridge.beginSession(TestSession.unlocked)
                bridge.beginSession(TestSession.onboarding)
            }
        }
    }

    @Test("endSession with no active session exits")
    func endWithoutSession() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let bridge = ModuleBridge()
                bridge.bootstrap()
                bridge.endSession()
            }
        }
    }

    @Test("authenticateSession with no active session exits")
    func authenticateWithoutSession() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let bridge = ModuleBridge()
                bridge.bootstrap()
                bridge.authenticateSession()
            }
        }
    }

    @Test("deauthenticateSession with no active session exits")
    func deauthenticateWithoutSession() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let bridge = ModuleBridge()
                bridge.bootstrap()
                bridge.deauthenticateSession()
            }
        }
    }
}
