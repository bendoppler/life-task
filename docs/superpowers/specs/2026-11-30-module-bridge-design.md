# ModuleBridge: Design

Status: approved by the owner on 2026-12-01. The implementation plan follows in `docs/superpowers/plans/`.

## Context and why
The framework (`ai-framework/`) describes ModuleBridge as the wiring every feature depends on, but it doesn't exist in code yet. Only `DatabaseKit` is built. The owner wants it built first, on its own and done well, before any feature. They consider the framework docs the improved version of their 2023 library (`bendoppler/pd-module-bridge`). The most important rule is that **features never call each other**, because that coupling is the tech debt the 2023 example showed. Only the App layer coordinates between features.

## Goals
- A `ModuleBridge` Swift package matching `ai-framework/prompts/architecture.md` and `contracts/code-contract.md`:
  - feature registration (`register`, used by generated code) and shared capabilities (`provide` / `capability`), both keyed by protocol type. The App reaches features through the generated `Modules`, not a `resolve` call;
  - two-phase loading through `bootstrap()`: `moduleDidLoad` runs for all modules, then `moduleDidConnect`;
  - scene callbacks, renamed so features know they come from the scene: `sceneDidBecomeActive`, `sceneDidBecomeInactive`, `sceneDidEnterBackground` (owner's request). They take no parameters.
- **Make feature-to-feature calls impossible to compile** (owner chose this over relying on review).
- The **`modules.yml` code generator** the docs describe, which turns the module list into Swift registration code, so modules are never registered by hand (owner's request).
- Fully tested, with tests written first.
- Framework docs updated to the real API.

## Non-goals (this project)
- Wiring ModuleBridge into the Xcode app, StateStreamKit, the password manager, and the LocalVault rename. All parked.
- From the 2023 library: plist loading with `NSClassFromString` and string module identifiers are not carried over. **Sessions** and **parent/child bridges** are carried over (see below), reworked so they can't be used for feature-to-feature calls.

## Anti-goals
- Any way for a feature to obtain another feature: no `resolve` reachable from module code, and no back door through `capability`.
- Silent misconfiguration. Wiring mistakes must stop the app immediately with a message naming the type, never fail quietly.
- Dependence on SwiftUI, UIKit or another package. ModuleBridge stays pure Swift.

## Approaches considered
- **A: exactly as the docs show.** Modules receive the full `ModuleBridge`, including `resolve`, and the rule is kept by review. Rejected: feature-to-feature calls would still compile.
- **B: compiler-enforced (chosen).** Modules receive a `ModuleContext` that only has `provide` and `capability`. Only the App layer holds `ModuleBridge` (`register`, `bootstrap()`, sessions, scene forwarding), wrapped by `ModuleStream`.
- Port of the 2023 runtime-loaded design: not chosen. The owner prefers the docs' design, and Swift 6 favours compile-time checks.

## Design

### Package: two products, so features can't even name the bridge
`Packages/ModuleBridge/`, Swift tools 6.0, platforms iOS 18 / macOS 15 (as for all packages), no external dependencies, Swift 6 language mode. Everything is `@MainActor`.

| Target / product | Contains | Who depends on it |
|---|---|---|
| `FeatureModuleKit` | `FeatureModule`, `ModuleContext` | feature implementation targets |
| `ModuleBridge` | `ModuleBridge` (depends on `FeatureModuleKit`) | the App layer only |
| `ModuleBridgeTests` | tests for both | — |

The two targets share the capability store through Swift's `package` access, so `ModuleContext`'s internals stay hidden from features. Feature Protocol targets no longer need any ModuleBridge import, because `FeatureModule` conformance lives in the implementation target.

### Public API
```swift
@MainActor public protocol FeatureModule: AnyObject {
    init()                                          // the generated registration creates modules this way
    func moduleDidLoad(context: ModuleContext)      // Phase 1: build internals, provide capabilities
    func moduleDidConnect(context: ModuleContext)   // Phase 2: look up capabilities
    func sceneDidBecomeActive()                     // scenePhase became .active
    func sceneDidBecomeInactive()                   // scenePhase became .inactive (app switcher, a call)
    func sceneDidEnterBackground()                  // scenePhase became .background
}
// Every method has an empty default implementation, so a module writes only what it needs.
// Scene callbacks are named after the scene (as in UISceneDelegate) so a feature can tell what changed.
// They take no context: provide and capability belong to the two load phases only.

@MainActor public final class ModuleContext {          // what features get: no resolve
    public func provide<T>(_ type: T.Type, instance: T)
    public func capability<T>(_ type: T.Type) -> T
}

@MainActor public final class ModuleBridge {           // what only the App layer holds
    public init()
    public func register<P>(_ type: P.Type, module: some FeatureModule)  // used by the generated code
    public func provide<T>(_ type: T.Type, instance: T)                   // App-provided capabilities, before bootstrap
    public func capability<T>(_ type: T.Type) -> T
    public func bootstrap()
    public func sceneDidBecomeActive()      // the App calls these from .onChange(of: scenePhase)
    public func sceneDidBecomeInactive()
    public func sceneDidEnterBackground()
}
```
- **No public `resolve` on `ModuleBridge`.** The App reaches features only through the generated `Modules` value (see Code generator), so using a module that isn't in `modules.yml` fails to compile (owner's request).
- **Keys**: `ObjectIdentifier` of the metatype, so protocols are passed as `(any X).self` / `X.self`.
- **Order**: modules are called in registration order, in every phase and scene callback.
- **`ModuleContext`** is created by the bridge and shares the bridge's capability store. It cannot be created outside the package (`internal init`).

### Code generator (`modules.yml` → `ModuleRegistration.generated.swift`)
**Input**: `modules.yml` at the repo root, in the format already defined in `ai-framework/prompts/architecture.md`:
```yaml
modules:
  - protocol: VaultProviding        # feature protocol, in the Protocol target
    module: VaultModule              # FeatureModule class, in the implementation target
    package: Vault                   # implementation target to import
    protocolPackage: VaultProtocol   # Protocol target to import
```
plus a list of session names (owner's request, so session names are checked at compile time):
```yaml
sessions:
  - unlocked
```
This project adds the file with both lists empty (`modules: []`, `sessions: []`).

**Output**: one Swift file. Imports are sorted and de-duplicated, and modules are registered in file order:
```swift
// GENERATED by generate-modules from modules.yml. Do not edit.
import FeatureModuleKit
import ModuleBridge
import Vault
import VaultProtocol

/// The only session names the App can use. Typos fail to compile.
enum AppSession: String, SessionName {
    case unlocked
}

/// Typed access to every module in modules.yml. There is no other way to reach a feature,
/// so using a feature that isn't listed fails to compile.
@MainActor
struct Modules {
    let vault: any VaultProviding
}

@MainActor
enum ModuleRegistration {
    /// Registers every module, runs bridge.bootstrap(), then returns typed access.
    /// The App provides its own capabilities on the bridge before calling this.
    static func bootstrap(_ bridge: ModuleBridge) -> Modules {
        let vault = VaultModule()
        bridge.register((any VaultProviding).self, module: vault)
        bridge.bootstrap()
        return Modules(vault: vault)
    }
}
```
- **Property names** come from the module class name, minus its `Module` suffix, in lowerCamelCase (`VaultModule` becomes `vault`). The generator rejects duplicates.
- **`Modules` only exists after `bootstrap()`**, because `ModuleRegistration.bootstrap(_:)` is the only thing that creates it. The App therefore can't call a feature before it has loaded.
- **An empty `sessions:` list** still produces a valid `AppSession` with no cases.

**Tool**: a separate package, `Packages/ModuleCodegen`:
- a library target `ModuleCodegenCore` that parses, validates and renders, and is unit-tested;
- an executable `generate-modules`, run as `swift run --package-path Packages/ModuleCodegen generate-modules modules.yml <output path>`.

It has no dependencies: a small strict parser reads exactly this YAML shape, so the tool doesn't pull in a YAML library. It's a build tool, so it isn't a shared package that features depend on.

**Validation**: errors give the line number and stop with a non-zero exit, writing nothing:
- unknown or missing keys;
- names that aren't valid Swift identifiers;
- a protocol, module, derived property name or session name listed twice.

**When it runs**: the Orchestrator runs it after editing `modules.yml`, as `orchestrator.md` already says (the command gets updated). The output path is set when ModuleBridge is wired into the app, which is a later project. Until then it's exercised by tests.

### Sessions (from the 2023 `SessionBridge`, driven by the App)
Modules that care about a session (logged in, unlocked) opt in with a second protocol in `FeatureModuleKit`:
```swift
/// What the App passes in: only the generated AppSession conforms (see Code generator).
public protocol SessionName: Sendable { var rawValue: String { get } }

/// What modules receive. Modules can read it but not create one.
public struct SessionIdentifier: Hashable, Sendable {
    public let rawValue: String
    package init(rawValue: String)
}

@MainActor public protocol SessionModule: FeatureModule {
    func sessionWillBegin(_ id: SessionIdentifier)
    func sessionDidBegin(_ id: SessionIdentifier)
    func sessionWillEnd(_ id: SessionIdentifier)
    func sessionDidEnd(_ id: SessionIdentifier)
    func sessionDidAuthenticate(_ id: SessionIdentifier)
    func sessionDidDeauthenticate(_ id: SessionIdentifier)
}   // all with empty defaults
```
Only the App drives sessions, through `ModuleBridge` (owner's choice; matches "only the App coordinates"):
```swift
public func beginSession(_ name: some SessionName) // e.g. bridge.beginSession(AppSession.unlocked)
                                                   // will-begin to all, then did-begin to all
public func endSession()                           // will-end to all, then did-end to all
public func authenticateSession()                  // did-authenticate to all
public func deauthenticateSession()                // did-deauthenticate to all
public var currentSession: SessionIdentifier? { get }
```
- Events go to every module that conforms to `SessionModule`, in registration order. Modules that don't conform are skipped.
- Each "will" event reaches every module before any "did" event, mirroring the two load phases.
- An auth feature never begins a session itself. It reports its state to the App (for example through an `AsyncStream` on its feature protocol), and the App calls the bridge.

### ModuleStream: the long-lived connection sessions run on (owner's "client stream")
The owner's model is **HTTP over TCP**. The **stream** is like a TCP connection: opened once at launch, it sets up dependencies, registers and bootstraps every module, and stays open for the app's life. **Module sessions** are like HTTP sessions: many over one stream, one at a time. Features see sessions, never the stream. This replaces the 2023 `App` / `AppSession` / `SessionModuleService.shared` trio with one entry point.

```swift
// App layer, once at launch
ModuleStream.shared.open { deps in
    deps.provide((any DatabaseProviding).self, instance: database)  // App-level dependencies
}                                                   // registers all modules, bootstraps

// App layer, afterwards
ModuleStream.shared.modules.vault                   // typed access (generated Modules)
ModuleStream.shared.beginSession(.unlocked)         // generated AppSession names
ModuleStream.shared.endSession()
ModuleStream.shared.scenePhaseChanged(to: phase)    // from SwiftUI .onChange(of: scenePhase)
```
- **In the package, `ModuleBridge` product:** a generic engine, `ModuleStreamEngine<Modules, Session: SessionName>`. It owns a `ModuleBridge` and offers `open(_:)`, `modules`, the four session calls, `currentSession` and the three `scene…` calls. `open` hands the App a `DependencyProvider` that can only `provide`. The engine is fully unit-tested and has no SwiftUI.
- **Generated into the App:** a small `@MainActor final class ModuleStream` with `static let shared`, which wraps `ModuleStreamEngine<Modules, AppSession>` built on `ModuleRegistration.bootstrap`. It forwards the engine's API, and adds `scenePhaseChanged(to: ScenePhase)`, mapping SwiftUI's phases to the three `scene…` calls. A generic type can't have its own `shared`, which is why this wrapper is generated.
- **The App uses only `ModuleStream`.** `ModuleBridge` stays public only because the generated code needs it. The docs say the App never touches the bridge directly.
- **Tests and previews** create their own engine with fixture modules. `shared` is just the app's instance, so no global state leaks between tests.

### Child bridges (from the 2023 parent/child bridges, made safe)
A big feature can own a small tree of sub-modules that only it knows about. This replaces 2023's `RootModuleBridgeProtocol` / `childBridge`.
```swift
// FeatureModuleKit
extension ModuleContext {
    /// Only in moduleDidLoad, at most once per module. The calling module owns the child.
    public func makeChildBridge() -> ChildModuleBridge
}

@MainActor public final class ChildModuleBridge {
    public func register<P>(_ type: P.Type, module: some FeatureModule)  // the owner's sub-modules
    public func resolve<P>(_ type: P.Type) -> P                           // only those sub-modules, only after bootstrap
}
```
- **Capabilities flow down, features never cross.** A sub-module's `capability` looks in its own child scope first, then the parent's, up to the App. `resolve` on a child finds only that child's sub-modules. Neither a child nor its sub-modules can reach the parent's features. This fixes the 2023 parent fallback, which let children resolve parent features.
- **Capabilities a child provides stay in that child.** The parent never sees them.
- **Only the owner resolves its sub-modules.** Sub-modules get a `ModuleContext` like any module, with no `resolve`.
- **One `bootstrap()` for the whole tree, phase by phase.** Phase 1 runs for the App's modules, then each child's sub-modules (depth-first, in registration order). Phase 2 then runs in the same order. Children's phase-2 lookups therefore see every capability provided anywhere above them in phase 1.
- **Scene and session events reach the whole tree,** depth-first. An owning module hears each event before its sub-modules, and every "will" session event reaches the whole tree before any "did".
- **Children can nest** (a sub-module may own its own child).
- **Registration for children is done by hand,** inside the owner's `moduleDidLoad`. `modules.yml` and the generator cover only the App's top-level modules.

### Rules the bridge enforces (each a `preconditionFailure` naming the type)
| Mistake | Why it stops the app |
|---|---|
| Registering the same protocol twice, or a module that doesn't conform to it | ambiguous or broken wiring |
| `capability` of an unprovided type, or child `resolve` of an unregistered sub-module | missing wiring |
| Providing the same capability type twice | ambiguous wiring |
| `register` after `bootstrap()`, or calling `bootstrap()` twice | modules would miss a phase |
| `provide` with a registered feature protocol as the key, or with a registered module as the instance | the back door: one feature handing itself to another through `capability` |
| `provide` during or after phase 2 | providers must finish in phase 1, so phase 2 lookups never depend on order |
| `capability` from a module during phase 1 | the docs only allow lookups in phase 2 |
| Scene callbacks before `bootstrap()` | modules aren't loaded yet |
| Any session call before `bootstrap()` | modules aren't loaded yet |
| `ModuleStream.open` twice | one stream per app, like one connection |
| `modules`, session calls or scene calls on a stream that isn't open | nothing runs before the connection exists |
| `beginSession` while a session is active | one session at a time; end the old one first |
| `endSession`, `authenticateSession` or `deauthenticateSession` with no active session | nothing to end or authenticate |
| `makeChildBridge` outside `moduleDidLoad`, or twice by the same module | children must join phase 1 so they get both phases |
| Registering on a `ChildModuleBridge` after its phase 1, or `resolve` on it before its phase 2 is done | sub-modules would miss a phase or be used before they're built |
| `provide` with a `ChildModuleBridge` as the instance, or with any registered module anywhere in the tree as the instance | the back door again: handing a feature's internals to another feature |

Lookup failures stop the app rather than returning an optional, because they are always configuration bugs. Callers then use the result directly, as the docs' examples do (`let db = context.capability(…)`).

### Testing (Swift Testing, `swift test` on the owner's Mac)
- Spy modules record every callback into a shared log, so tests can check:
  - `bootstrap()` calls `moduleDidLoad` for all modules before any `moduleDidConnect`;
  - registration order is kept;
  - each scene callback reaches every module.
- Capabilities provided by the App before bootstrap and by a module in phase 1 are both visible to modules in phase 2 and to the App afterwards.
- Code generator:
  - parser cases: valid, empty, comments and blank lines, each error with the right line number;
  - golden-file tests for rendered output, covering one module, several modules, shared imports and an empty list;
  - an executable test: run on a fixture writes the golden file; on bad input it exits non-zero and writes nothing;
  - a compile check: output generated for two fixture modules and two sessions type-checks against the real `ModuleBridge`;
  - negative compile checks: `AppSession.typo` and `modules.notListed` both fail. These are run as scratch files and shown in the PR, not committed;
  - property names derived from module names, including duplicate detection.
- Sessions:
  - begin and end deliver will-then-did to every `SessionModule`, in order, with the right identifier;
  - plain `FeatureModule`s receive nothing;
  - `currentSession` tracks begin and end;
  - authenticate and deauthenticate are broadcast.
- ModuleStream engine:
  - `open` provides the App's dependencies before bootstrap, so modules see them in phase 2;
  - `modules` is available after `open`;
  - several sessions in sequence on one stream deliver the right events;
  - scene calls reach the modules.
- Child bridges:
  - phase order across a two-level and a three-level tree;
  - a sub-module sees capabilities from its own scope, its parent and the App;
  - the parent doesn't see the child's capabilities;
  - the owner can resolve its sub-modules;
  - scene and session events reach the tree in depth-first order, with every "will" before any "did".
- Every rule in the table above has an **exit test** (`#expect(processExitsWith: .failure)`, Swift 6.2+, available on macOS).
- A compile-time guarantee can't be unit-tested. The PR description shows two compiler errors from scratch files, which aren't committed: a target that depends only on `FeatureModuleKit` can't `import ModuleBridge`, and `ModuleContext` has no `resolve`.

### Docs updated to match
The load callbacks take `context: ModuleContext` instead of `bridge: ModuleBridge`. The scene callbacks are renamed `scene…` and take no parameter. Feature `Package.swift` templates depend on the `FeatureModuleKit` product, and the Protocol target depends on nothing. Only the App depends on `ModuleBridge`. Files:
- `prompts/code.md`: the module template and the "Features that persist data" snippet;
- `prompts/architecture.md`: the ModuleBridge integration section;
- `contracts/code-contract.md`: two-phase lifecycle;
- `contracts/architecture-contract.md`: rules 3 and 8.

They also document the generator:
- the `init()` requirement and the `sessions:` list in `modules.yml`;
- the `swift run … generate-modules` command in `orchestrator.md`;
- that the App opens `ModuleStream.shared` once at launch and goes through it for modules, sessions and scene phases, never registering, resolving or naming sessions by hand;
- the stream/session model, explained with the owner's HTTP-over-TCP analogy.

### Delivery
Each PR is under 500 lines, stacked with `gh stack`, and reviewed in a batch. All work happens in `~/Developer/life-task` on the owner's Mac, on a new branch from `main`.
1. ModuleBridge package, both targets: registration, capabilities, bootstrap and scene callbacks, with tests (about 180 lines of code plus about 300 of tests).
2. Sessions: `SessionModule` and the bridge's session methods, with tests (about 80 lines of code plus about 180 of tests).
3. Child bridges: `makeChildBridge`, `ChildModuleBridge`, capability inheritance, and event forwarding through the tree, with tests (about 120 lines of code plus about 240 of tests).
4. ModuleStream engine: `ModuleStreamEngine` and `DependencyProvider`, with tests (about 100 lines of code plus about 170 of tests).
5. Code generator: `Packages/ModuleCodegen` with tests (generated `AppSession`, `Modules`, `ModuleRegistration.bootstrap` and the `ModuleStream` wrapper with `shared`), plus `modules.yml` with empty lists (about 290 lines of code plus about 260 of tests).
6. Framework docs update: the stream and session model, child bridges and when to use one, the `init()` requirement, and the generator command in `orchestrator.md`.

### Verification
- `swift test --package-path Packages/ModuleBridge` on the Mac: every test passes, run 5 times in a row (the earlier DatabaseKit flake showed why).
- No compiler warnings.
- A scratch check, deleted afterwards, confirms that calling `resolve` on a `ModuleContext` fails to compile.

### Calls I made (owner to check)
1. **Two products.** `FeatureModuleKit` is for features and `ModuleBridge` is for the App, so a feature can't name the bridge at all. A single product would let a feature declare `init(bridge: ModuleBridge)`.
2. **The capability back door is closed.** `provide` refuses a registered feature protocol as the key, and refuses a registered module instance as the value.
3. **`ModuleBridge` has no public `resolve`.** The App reaches features only through the generated `Modules`, which `ModuleRegistration.bootstrap(_:)` returns after bootstrapping, so it can't call a feature that hasn't loaded or isn't listed. Session names are a generated `AppSession` enum. Both guarantees stop typos and unlisted names, not someone deliberately writing their own conforming type, which review catches.
4. **Lookups never return an optional.** A missing registration or capability stops the app with the type's name, because it's always a wiring bug.
5. **The generator is its own package and executable,** with a hand-written strict parser, so there's no YAML dependency. `FeatureModule` requires `init()` so the generated code can create modules.
6. **One session at a time.** "Will" events reach every module before any "did" events. Session calls outside those rules stop the app.
7. **2023 names are modernised:** `SessionModuleProtocol` becomes `SessionModule`, with `session…` method names, and `RootModuleBridgeProtocol.childBridge` becomes `ModuleContext.makeChildBridge()`.
8. **Child bridges inherit capabilities, never features,** fixing the 2023 parent fallback that let children resolve parent features. The whole tree shares one `bootstrap()` and one two-phase order. Child registration is done by hand; the generator covers top-level modules only.
9. **`ModuleStream` is generated around a tested generic engine.** Swift doesn't allow `static let shared` on a generic type, and `ScenePhase` must stay out of the UI-free package. The generated wrapper adds both.

### Left to the builder
File layout inside the package, the exact wording of failure messages, and how the internal stores are structured.
