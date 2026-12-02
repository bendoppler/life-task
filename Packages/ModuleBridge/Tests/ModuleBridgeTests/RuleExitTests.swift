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

@MainActor enum SavedContext { static var value: ModuleContext? }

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

    @Test("makeChildBridge in moduleDidConnect exits")
    func childBridgeInConnect() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let owner = TreeModule("A")
                owner.onConnect = { _ = $0.makeChildBridge() }
                let bridge = ModuleBridge()
                bridge.register(AlphaProviding.self, module: owner)
                bridge.bootstrap()
            }
        }
    }

    @Test("makeChildBridge twice by the same module exits")
    func childBridgeTwice() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let owner = TreeModule("A")
                owner.onLoad = { context in
                    _ = context.makeChildBridge()
                    _ = context.makeChildBridge()
                }
                let bridge = ModuleBridge()
                bridge.register(AlphaProviding.self, module: owner)
                bridge.bootstrap()
            }
        }
    }

    @Test("registering on a child after its phase 1 exits")
    func childRegisterLate() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let owner = TreeModule("A", subs: [TreeModule("A1")])
                let bridge = ModuleBridge()
                bridge.register(AlphaProviding.self, module: owner)
                bridge.bootstrap()
                owner.child?.register(SecondSub.self, module: TreeModule("A2"))
            }
        }
    }

    @Test("child resolve before its phase 2 is done exits")
    func childResolveEarly() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let owner = TreeModule("A", subs: [TreeModule("A1")])
                owner.onConnect = { [unowned owner] _ in _ = owner.child?.resolve(FirstSub.self) }
                let bridge = ModuleBridge()
                bridge.register(AlphaProviding.self, module: owner)
                bridge.bootstrap()
            }
        }
    }

    @Test("child resolve of an unregistered protocol exits")
    func childResolveUnregistered() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let owner = TreeModule("A", subs: [TreeModule("A1")])
                let bridge = ModuleBridge()
                bridge.register(AlphaProviding.self, module: owner)
                bridge.bootstrap()
                _ = owner.child?.resolve(SecondSub.self)
            }
        }
    }

    @Test("providing a ChildModuleBridge as a capability exits")
    func provideChildBridge() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let owner = TreeModule("A")
                owner.onLoad = { context in
                    context.provide(AnyObject.self, instance: context.makeChildBridge())
                }
                let bridge = ModuleBridge()
                bridge.register(AlphaProviding.self, module: owner)
                bridge.bootstrap()
            }
        }
    }

    @Test("a sibling providing another module's sub-module as a capability exits")
    func provideSubModule() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let sub = TreeModule("A1")
                let sibling = TreeModule("B")
                sibling.onLoad = { $0.provide(AnyObject.self, instance: sub) }
                let bridge = ModuleBridge()
                bridge.register(AlphaProviding.self, module: TreeModule("A", subs: [sub]))
                bridge.register(BetaProviding.self, module: sibling)
                bridge.bootstrap()
            }
        }
    }

    @Test("registering a sub-module already provided as a capability exits")
    func registerProvidedSubModule() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let sub = TreeModule("A1")
                let owner = TreeModule("A", subs: [sub])
                owner.onLoad = { $0.provide(AnyObject.self, instance: sub) }
                let bridge = ModuleBridge()
                bridge.register(AlphaProviding.self, module: owner)
                bridge.bootstrap()
            }
        }
    }

    @Test("a sub-module providing under a feature protocol registered at the root exits")
    func subModuleProvidesRootKey() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let sub = TreeModule("A1")
                sub.onLoad = { $0.provide(BetaProviding.self, instance: TreeModule("X")) }
                let bridge = ModuleBridge()
                bridge.register(AlphaProviding.self, module: TreeModule("A", subs: [sub]))
                bridge.register(BetaProviding.self, module: TreeModule("B"))
                bridge.bootstrap()
            }
        }
    }

    @Test("the parent does not see capabilities provided inside a child")
    func parentBlindToChild() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let sub = TreeModule("A1")
                sub.onLoad = { $0.provide(Settings.self, instance: Settings(theme: "child")) }
                let bridge = ModuleBridge()
                bridge.register(AlphaProviding.self, module: TreeModule("A", subs: [sub]))
                bridge.bootstrap()
                _ = bridge.capability(Settings.self)
            }
        }
    }

    @Test("a child lookup after its parent bridge is released exits")
    func parentReleased() async {
        let result = await #expect(processExitsWith: .failure, observing: [\.standardErrorContent]) {
            await MainActor.run {
                let sub = TreeModule("A1")
                sub.onLoad = { SavedContext.value = $0 }
                let owner = TreeModule("A", subs: [sub])
                var bridge: ModuleBridge? = ModuleBridge()
                bridge?.provide(Settings.self, instance: Settings(theme: "app"))
                bridge?.register(AlphaProviding.self, module: owner)
                bridge?.bootstrap()
                bridge = nil
                withExtendedLifetime(owner) { _ = SavedContext.value?.capability(Settings.self) }
            }
        }
        let stderr = String(decoding: result?.standardErrorContent ?? [], as: UTF8.self)
        #expect(stderr.contains("parent bridge released"))
    }

    @Test("opening a stream twice exits")
    func openTwice() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let engine = ModuleStreamEngine<Void, TestSession> { $0.bootstrap() }
                engine.open()
                engine.open()
            }
        }
    }

    @Test("a bootstrap closure that never bootstraps the bridge exits")
    func closureSkipsBootstrap() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                ModuleStreamEngine<Void, TestSession> { _ in }.open()
            }
        }
    }

    @Test("reading modules before open exits")
    func modulesBeforeOpen() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                let engine = ModuleStreamEngine<Int, TestSession> { $0.bootstrap(); return 1 }
                _ = engine.modules
            }
        }
    }

    @Test("reading modules inside the bootstrap closure exits")
    func modulesDuringBootstrap() async {
        let result = await #expect(processExitsWith: .failure, observing: [\.standardErrorContent]) {
            await MainActor.run {
                var engine: ModuleStreamEngine<Int, TestSession>?
                engine = ModuleStreamEngine<Int, TestSession> { bridge in
                    bridge.bootstrap()
                    return engine?.modules ?? 0
                }
                engine?.open()
            }
        }
        let stderr = String(decoding: result?.standardErrorContent ?? [], as: UTF8.self)
        #expect(stderr.contains("modules read before bootstrap finished: Int"))
    }

    @Test("beginSession before open exits")
    func engineBeginBeforeOpen() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                ModuleStreamEngine<Void, TestSession> { $0.bootstrap() }.beginSession(.unlocked)
            }
        }
    }

    @Test("a scene call before open exits")
    func engineSceneBeforeOpen() async {
        await #expect(processExitsWith: .failure) {
            await MainActor.run {
                ModuleStreamEngine<Void, TestSession> { $0.bootstrap() }.sceneDidBecomeActive()
            }
        }
    }
}
