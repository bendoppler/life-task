# ModuleBridge Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the ModuleBridge package (feature isolation the compiler enforces, two-phase bootstrap, scene callbacks, App-driven sessions, safe child bridges, the `ModuleStreamEngine`) and the `modules.yml` code generator, then update the framework docs.

**Architecture:** `Packages/ModuleBridge` has two products: `FeatureModuleKit` (what features import: `FeatureModule`, `ModuleContext`, sessions, `ChildModuleBridge`) and `ModuleBridge` (what only the App imports: `ModuleBridge`, `ModuleStreamEngine`, `DependencyProvider`). They share state through a `package`-access `ModuleStore` tree in `FeatureModuleKit`. `Packages/ModuleCodegen` turns `modules.yml` into a Swift file holding `AppSession`, `Modules`, `ModuleRegistration` and the `ModuleStream` wrapper.

**Tech Stack:** Swift 6.2 toolchain (Xcode 27.2), Swift tools 6.0, Swift 6 language mode, Swift Testing with exit tests, macOS 15 / iOS 18. No third-party dependencies.

**Spec:** `docs/superpowers/specs/2026-11-30-module-bridge-design.md`. Read it before starting any task.

## Global Constraints
- Platforms `[.iOS(.v18), .macOS(.v15)]`; `// swift-tools-version: 6.0`; Swift 6 language mode (the 6.0 default).
- No dependency outside the repo. No SwiftUI or UIKit in `Packages/ModuleBridge`. Generated code may import SwiftUI.
- Every public type and method is `@MainActor` (or a `Sendable` value).
- Wiring mistakes use `preconditionFailure("ModuleBridge: <what>: <type name via String(describing:)>")`. Never return an optional and never fail silently.
- Lookup keys are `ObjectIdentifier(T.self)`.
- Registration order is preserved in every phase and callback.
- Every rule in the spec's "Rules the bridge enforces" table has an exit test: `await #expect(processExitsWith: .failure) { await MainActor.run { … } }`. The body captures nothing.
- Each PR stays under 500 hand-written lines, tests included.
- All work and commands run on the owner's Mac in `~/Developer/life-task`, branch `claude/hopeful-lovelace-5cw5p6` (the stack base). Commit messages end with the session's `Co-Authored-By` / `Claude-Session` lines.
- Tests are written first. A task is done only when `swift test` for its package passes with no warnings.

## Review Focus
1. **A capability that is a value type (a struct) must provide and look up normally.** The "registered module instance" back-door check must not wrongly match boxed value types. Test in Task 2.
2. **The App calling `bridge.provide` after `bootstrap()` must stop the app** ("provide during or after phase 2"), not silently add a capability that modules never see. Exit test in Task 2.
3. **`modules.yml` saved with Windows line endings (CRLF) or trailing spaces must parse as normal.** A tab used for indentation must fail with a line-numbered error. Test in Task 7.
4. **Property names must compile for every module name:**
   - `DefaultModule` becomes `` `default` `` (Swift keywords get backticks);
   - `URLModule` becomes `url`, and `URLSessionModule` becomes `urlSession` (leading acronyms in lower case);
   - `Vault` (no `Module` suffix) becomes `vault`.

   Test in Task 8.
5. **Session events must reach sub-modules in a child bridge too,** with every "will" event reaching the whole tree before any "did". Test in Task 5.

---

## File structure

```
Packages/ModuleBridge/
  Package.swift
  Sources/FeatureModuleKit/
    FeatureModule.swift        FeatureModule protocol and empty defaults
    ModuleStore.swift          package: phase state, modules, capabilities, children, parent link
    ModuleContext.swift        what a module gets: provide, capability, makeChildBridge
    Session.swift              SessionName, SessionIdentifier, SessionModule and defaults
    ChildModuleBridge.swift    register and resolve for an owner's sub-modules
    TreeWalk.swift             package: depth-first phase and event delivery over the store tree
  Sources/ModuleBridge/
    ModuleBridge.swift         App-side: register, provide, capability, bootstrap, scene, sessions
    ModuleStreamEngine.swift   the generic stream engine
    DependencyProvider.swift   provide-only handle passed to open(_:)
  Tests/ModuleBridgeTests/
    Support/Spies.swift        CallLog, SpyModule, SpySessionModule, fixture protocols
    BootstrapTests.swift  CapabilityTests.swift  SceneTests.swift  SessionTests.swift
    ChildBridgeTests.swift  StreamEngineTests.swift  RuleExitTests.swift
Packages/ModuleCodegen/
  Package.swift
  Sources/ModuleCodegenCore/
    Manifest.swift             ModuleEntry, Manifest
    ManifestParser.swift       strict parser and validation, CodegenError(line:message:)
    PropertyName.swift         module name to property name
    Renderer.swift             Manifest to Swift source
  Sources/generate-modules/main.swift
  Tests/ModuleCodegenCoreTests/
    ParserTests.swift  PropertyNameTests.swift  RendererTests.swift  GenerateModulesTests.swift
    Fixtures/  (*.yml inputs, *.swift.golden outputs)
  Fixtures/GeneratedCheck/     a small package proving generated code compiles against ModuleBridge
modules.yml
```

---

## PR 1: core bridge

### Task 1: Package, `FeatureModule`, registration and two-phase bootstrap

**Files:**
- Create: `Packages/ModuleBridge/Package.swift`
- Create: `Sources/FeatureModuleKit/FeatureModule.swift`, `ModuleStore.swift`, `ModuleContext.swift`, `TreeWalk.swift`
- Create: `Sources/ModuleBridge/ModuleBridge.swift`
- Test: `Tests/ModuleBridgeTests/Support/Spies.swift`, `BootstrapTests.swift`

**Interfaces:**
- Produces:
  - **Package manifest:** products `.library(name: "FeatureModuleKit")` and `.library(name: "ModuleBridge")`. Target `ModuleBridge` depends on `FeatureModuleKit`. Test target `ModuleBridgeTests` depends on both.
  - **`FeatureModule`:** `@MainActor public protocol FeatureModule: AnyObject` with `init()`, `moduleDidLoad(context:)`, `moduleDidConnect(context:)`, `sceneDidBecomeActive()`, `sceneDidBecomeInactive()` and `sceneDidEnterBackground()`. Every method except `init()` has an empty default in an extension.
  - **`ModuleContext`:** `@MainActor public final class ModuleContext`, with only a `package init(store:owner:)` in this task.
  - **`ModuleStore`:** `package final class ModuleStore`, containing:
    - `enum Phase { case registering, loading, connecting, running }`;
    - `modules: [(key: ObjectIdentifier, module: any FeatureModule, context: ModuleContext)]`;
    - `parent: ModuleStore?`, `children: [(owner: ObjectIdentifier, store: ModuleStore)]`, `phase`.
  - **`ModuleBridge`:** `@MainActor public final class ModuleBridge` with `public init()`, `public func register<P>(_ type: P.Type, module: some FeatureModule)` and `public func bootstrap()`.
  - **Test helpers:** `CallLog` (`entries: [String]`); `SpyModule(name:log:)`, which writes `"<name>.load"` and `"<name>.connect"`; fixture protocols `AlphaProviding` and `BetaProviding`, which the spies conform to.

  Tests register spy *instances* built with `init(name:log:)`. Spies also need the required `init()`, which tests never use, so it delegates to `init(name: "unused", log: CallLog())`.

- [ ] **Step 1: Write the failing tests** in `BootstrapTests.swift`:
  - `@Test("bootstrap loads every module before connecting any")`: register spies A then B, bootstrap, then `#expect(log.entries == ["A.load", "B.load", "A.connect", "B.connect"])`.
  - `@Test("registration order is kept")`: register C, A, B, then expect loads in the order C, A, B.
- [ ] **Step 2: Run** `swift test --package-path Packages/ModuleBridge --filter BootstrapTests`. Expected: build failure (types missing).
- [ ] **Step 3: Implement.** `register` checks `module as? P != nil` and stores the module with a fresh `ModuleContext(store:owner:)`. `bootstrap()` sets the phase to `.loading` and runs `TreeWalk.loadAll(store)`, then `.connecting` and `TreeWalk.connectAll(store)`, then `.running`. `TreeWalk` walks only the root store for now; children come in Task 5.
- [ ] **Step 4: Run** the same command. Expected: PASS, no warnings.
- [ ] **Step 5: Commit** `feat(ModuleBridge): package, FeatureModule, registration and two-phase bootstrap`.

### Task 2: Capabilities, with phase rules and the back door closed

**Files:**
- Modify: `ModuleStore.swift`, `ModuleContext.swift`, `ModuleBridge.swift`
- Test: `CapabilityTests.swift`, `RuleExitTests.swift`

**Interfaces:**
- Produces:
  - `ModuleContext.provide<T>(_ type: T.Type, instance: T)` and `ModuleContext.capability<T>(_ type: T.Type) -> T`.
  - `ModuleBridge.provide<T>(_:instance:)` and `ModuleBridge.capability<T>(_:) -> T`.
  - The capability store lives in `ModuleStore` as `capabilities: [ObjectIdentifier: Any]`.

- [ ] **Step 1: Write the failing tests:**
  - `@Test("a capability provided by the App is visible to modules in phase 2")`
  - `@Test("a capability provided by a module in phase 1 is visible to other modules in phase 2 and to the App after bootstrap")`
  - `@Test("a struct capability can be provided and looked up")` (Review Focus 1)
  - Exit tests, one `@Test` each:
    - providing the same type twice;
    - `capability` of a missing type;
    - a module calling `provide` in `moduleDidConnect`;
    - the App calling `bridge.provide` after `bootstrap()` (Review Focus 2);
    - a module calling `capability` in `moduleDidLoad`;
    - providing with a registered feature protocol as the key (`AlphaProviding.self`);
    - providing a registered module as the instance (under an unrelated key such as `AnyObject.self`).
- [ ] **Step 2: Run** `swift test --package-path Packages/ModuleBridge --filter "CapabilityTests|RuleExitTests"`. Expected: FAIL.
- [ ] **Step 3: Implement.** `ModuleContext.provide` is allowed only while the store's phase is `.loading`. `ModuleBridge.provide` is allowed only in `.registering`. `ModuleContext.capability` is allowed from `.connecting` on. `ModuleBridge.capability` is always allowed. For the back door, refuse the key if it is in `modules.map(\.key)`, and refuse the instance if it is an object (`type(of: instance) is AnyClass`) that is `===` to any registered module.
- [ ] **Step 4: Run.** Expected: PASS.
- [ ] **Step 5: Commit** `feat(ModuleBridge): capabilities with phase rules and back-door checks`.

### Task 3: Scene callbacks and the remaining core rules

**Files:**
- Modify: `ModuleBridge.swift`, `TreeWalk.swift`
- Test: `SceneTests.swift`, `RuleExitTests.swift`

**Interfaces:**
- Produces: `ModuleBridge.sceneDidBecomeActive()`, `sceneDidBecomeInactive()` and `sceneDidEnterBackground()`, delivered through `TreeWalk.deliver(_ store:, _ event: (any FeatureModule) -> Void)`, which Tasks 4 and 5 reuse.

- [ ] **Step 1: Write the failing tests:**
  - `@Test("each scene callback reaches every module in order")`: the log gets `"A.active"`, `"B.active"`, and so on.
  - Exit tests:
    - registering the same protocol twice;
    - registering a module that doesn't conform to the protocol;
    - `register` after `bootstrap()`;
    - calling `bootstrap()` twice;
    - a scene call before `bootstrap()`.
- [ ] **Step 2: Run** `--filter "SceneTests|RuleExitTests"`. Expected: FAIL.
- [ ] **Step 3: Implement.** Scene methods require the `.running` phase, then call `TreeWalk.deliver`.
- [ ] **Step 4: Run all** of `swift test --package-path Packages/ModuleBridge`. Expected: PASS, no warnings.
- [ ] **Step 5: Commit** `feat(ModuleBridge): scene callbacks and core wiring rules`.
- [ ] **Step 6: Compile-error demo.** Create a scratch package outside the repo, under `/tmp` on the Mac, that depends only on `FeatureModuleKit`. Show that `import ModuleBridge` fails, and that `context.resolve(…)` fails with "has no member 'resolve'". Save both error lines for the PR description, then delete the scratch package.
- [ ] **Step 7: Open PR 1** with `gh stack` (base `main`), titled `feat(ModuleBridge): core bridge (1/6)`. Paste the two compile errors into the description.

---

## PR 2: sessions

### Task 4: `SessionModule` and App-driven sessions

**Files:**
- Create: `Sources/FeatureModuleKit/Session.swift`
- Modify: `ModuleBridge.swift`, `ModuleStore.swift`
- Test: `SessionTests.swift`, `RuleExitTests.swift`

**Interfaces:**
- Produces:
  - `public protocol SessionName: Sendable { var rawValue: String { get } }`.
  - `public struct SessionIdentifier: Hashable, Sendable { public let rawValue: String; package init(rawValue: String) }`.
  - `@MainActor public protocol SessionModule: FeatureModule`, with the six `session…(_ id: SessionIdentifier)` methods and empty defaults.
  - On `ModuleBridge`: `beginSession(_ name: some SessionName)`, `endSession()`, `authenticateSession()`, `deauthenticateSession()` and `public var currentSession: SessionIdentifier? { get }`.
  - Test helpers: `SpySessionModule`, which logs `"<name>.willBegin:<id>"` and so on, and `enum TestSession: String, SessionName { case unlocked, onboarding }`.

- [ ] **Step 1: Write the failing tests:**
  - `@Test("begin delivers will-begin to every session module before any did-begin")`: with A and B, expect `["A.willBegin:unlocked", "B.willBegin:unlocked", "A.didBegin:unlocked", "B.didBegin:unlocked"]`.
  - `@Test("end delivers will-end then did-end and clears currentSession")`.
  - `@Test("plain FeatureModules receive no session events")`.
  - `@Test("authenticate and deauthenticate reach every session module")`.
  - `@Test("two sessions in sequence carry their own identifiers")`.
  - Exit tests:
    - a session call before `bootstrap()`;
    - `beginSession` while one is active;
    - `endSession`, `authenticateSession` or `deauthenticateSession` with no active session (one test each).
- [ ] **Step 2: Run** `--filter "SessionTests|RuleExitTests"`. Expected: FAIL.
- [ ] **Step 3: Implement.** Each session method checks the phase is `.running` and the session state. "Will" events and "did" events are separate `TreeWalk.deliver` passes, filtering with `as? SessionModule`.
- [ ] **Step 4: Run all.** Expected: PASS.
- [ ] **Step 5: Commit** `feat(ModuleBridge): App-driven sessions`, then open PR 2 on top of PR 1 (`… sessions (2/6)`).

---

## PR 3: child bridges

### Task 5: `ChildModuleBridge` and the store tree

**Files:**
- Create: `Sources/FeatureModuleKit/ChildModuleBridge.swift`
- Modify: `ModuleContext.swift`, `ModuleStore.swift`, `TreeWalk.swift`
- Test: `ChildBridgeTests.swift`, `RuleExitTests.swift`

**Interfaces:**
- Produces:
  - `ModuleContext.makeChildBridge() -> ChildModuleBridge`.
  - `@MainActor public final class ChildModuleBridge`, with `register<P>(_:module:)` and `resolve<P>(_:) -> P`.
  - `ModuleStore` gains `parent` lookup for capabilities, plus tree-wide sets: `allModuleKeys` and `allModuleObjects` (computed from the root down).

**Ordering, exactly:**
- **Phase 1:** load each module of a store in order, then recurse phase 1 into each child store in creation order.
- **Phase 2:** the same order.
- **Events (scene and session):** for each module in order, deliver to the module, then to its own child subtree.
- **Session "will" passes** cover the whole tree before any "did" pass.

- [ ] **Step 1: Write the failing tests:**
  - `@Test("phase order across a two-level tree")`: the root has A, which owns a child with A1 and A2, and B. Expect loads `A, B, A1, A2`, then connects `A, B, A1, A2`.
  - `@Test("phase order across a three-level tree")`: A1 owns a grandchild with A1x. Expect loads `A, B, A1, A2, A1x`, with connects in the same order.
  - `@Test("a sub-module sees capabilities from its child scope, its parent and the App")`.
  - `@Test("the parent does not see capabilities provided inside a child")`: checked through `bridge.capability` exiting (an exit test).
  - `@Test("the owner resolves its sub-modules after bootstrap")`.
  - `@Test("scene events reach the tree owner-first, depth-first")`: expect `A, A1, A2, B`.
  - `@Test("session will-events reach the whole tree before any did-event")` (Review Focus 5).
  - Exit tests:
    - `makeChildBridge` in `moduleDidConnect`;
    - `makeChildBridge` twice;
    - registering on a child after its phase 1;
    - child `resolve` before its phase 2 is done;
    - child `resolve` of an unregistered protocol;
    - providing a `ChildModuleBridge` as a capability;
    - providing a sub-module as a capability.
- [ ] **Step 2: Run** `--filter "ChildBridgeTests|RuleExitTests"`. Expected: FAIL.
- [ ] **Step 3: Implement** recursion in `TreeWalk`. A child store's `capability` falls back to `parent`. Back-door checks use the tree-wide sets.
- [ ] **Step 4: Run all.** Expected: PASS.
- [ ] **Step 5: Commit** `feat(ModuleBridge): child bridges that inherit capabilities, never features`, then open PR 3 (`… child bridges (3/6)`).

---

## PR 4: stream engine

### Task 6: `ModuleStreamEngine` and `DependencyProvider`

**Files:**
- Create: `Sources/ModuleBridge/ModuleStreamEngine.swift`, `DependencyProvider.swift`
- Test: `StreamEngineTests.swift`, `RuleExitTests.swift`

**Interfaces:**
- Consumes: everything on `ModuleBridge` from Tasks 1 to 4.
- Produces:
  - `@MainActor public struct DependencyProvider` with `public func provide<T>(_ type: T.Type, instance: T)` and a `package init(bridge:)`.
  - `@MainActor public final class ModuleStreamEngine<Modules, Session: SessionName>`, with:
    - `public init(bootstrap: @escaping @MainActor (ModuleBridge) -> Modules)`;
    - `public func open(_ setUp: (DependencyProvider) -> Void = { _ in })`;
    - `public var modules: Modules { get }`;
    - `beginSession(_: Session)`, `endSession()`, `authenticateSession()`, `deauthenticateSession()`, `currentSession`;
    - `sceneDidBecomeActive()`, `sceneDidBecomeInactive()`, `sceneDidEnterBackground()`.

- [ ] **Step 1: Write the failing tests:**
  - `@Test("open provides App dependencies before bootstrap so modules see them in phase 2")`.
  - `@Test("modules is the value the bootstrap closure returned")`.
  - `@Test("several sessions in sequence on one stream")`.
  - `@Test("scene calls reach modules")`.
  - Exit tests: `open` twice, and `modules`, `beginSession` or `sceneDidBecomeActive` before `open` (one test each).
- [ ] **Step 2: Run** `--filter "StreamEngineTests|RuleExitTests"`. Expected: FAIL.
- [ ] **Step 3: Implement.** `open` runs `setUp(DependencyProvider(bridge:))`, then `modules = bootstrap(bridge)`. Everything else forwards to the bridge after checking the stream is open.
- [ ] **Step 4: Run all**, 5 times in a row. Expected: 5 passes, no warnings.
- [ ] **Step 5: Commit** `feat(ModuleBridge): ModuleStreamEngine`, then open PR 4 (`… stream engine (4/6)`).

---

## PR 5: code generator

### Task 7: Manifest parser

**Files:**
- Create: `Packages/ModuleCodegen/Package.swift` (library `ModuleCodegenCore`, executable `generate-modules`, test target)
- Create: `Sources/ModuleCodegenCore/Manifest.swift`, `ManifestParser.swift`
- Test: `ParserTests.swift`, `Fixtures/*.yml`

**Interfaces:**
- Produces:
  - `public struct ModuleEntry: Equatable { protocolName, module, package, protocolPackage: String; line: Int }`. `==` ignores `line`, which the renderer uses for its errors.
  - `public struct Manifest: Equatable { modules: [ModuleEntry]; sessions: [String] }`.
  - `public struct CodegenError: Error, Equatable { line: Int; message: String }`.
  - `public enum ManifestParser { static func parse(_ text: String) throws(CodegenError) -> Manifest }`.

**The grammar the parser accepts:**
- Top-level keys are `modules:` and `sessions:`, each either `[]` on the same line or a block list.
- A module item starts `  - <key>: <value>`, and its other keys sit at four spaces.
- Each item has exactly the keys `protocol`, `module`, `package` and `protocolPackage`, in any order.
- Session items are `  - <name>`.
- `#` starts a comment anywhere. Blank lines are ignored. `\r` and trailing spaces are stripped.

**Errors, each with a line number:**
- unknown key;
- missing key (reported at the item's first line);
- a tab in indentation;
- a value that isn't a Swift identifier (`[A-Za-z_][A-Za-z0-9_]*`);
- a duplicate protocol, module or session name.

- [ ] **Step 1: Write the failing tests:**
  - valid full manifest;
  - `modules: []` and `sessions: []`;
  - comments and blank lines;
  - CRLF and trailing spaces (Review Focus 3);
  - each error above, with an exact `line` and `message`. Use messages from one table in `ManifestParser`, for example `"unknown key 'protcol'"`, `"missing key 'package'"`, `"tab used for indentation"`, `"'1Vault' is not a Swift identifier"`, `"duplicate module 'VaultModule'"`.
- [ ] **Step 2: Run** `swift test --package-path Packages/ModuleCodegen --filter ParserTests`. Expected: FAIL.
- [ ] **Step 3: Implement** a line-based state machine. No YAML library.
- [ ] **Step 4: Run.** Expected: PASS.
- [ ] **Step 5: Commit** `feat(ModuleCodegen): strict modules.yml parser`.

### Task 8: Property names, rendering and the executable

**Files:**
- Create: `Sources/ModuleCodegenCore/PropertyName.swift`, `Renderer.swift`, `Sources/generate-modules/main.swift`
- Test: `PropertyNameTests.swift`, `RendererTests.swift`, `GenerateModulesTests.swift`, `Fixtures/*.swift.golden`

**Interfaces:**
- Produces:
  - `public enum PropertyName { static func make(fromModule name: String) -> String }`.
  - `public enum Renderer { static func render(_ m: Manifest) throws(CodegenError) -> String }`. It throws on duplicate derived property names, using the second entry's `line`.
  - Executable: `generate-modules <input.yml> <output.swift>`. It writes the output atomically only on success. On error it prints `modules.yml:<line>: error: <message>` to stderr and exits 1.

**`PropertyName.make` rules** (Review Focus 4):
1. Drop a trailing `Module` unless the name is exactly `Module`.
2. Lower-case the leading run of capitals, keeping the last capital when a lowercase letter follows it: `URLSession` becomes `urlSession`, `URL` becomes `url`, `Vault` becomes `vault`.
3. Wrap Swift keywords in backticks (`default`, `class`, `struct` and the rest of the reserved-word list).

**Rendered file layout** (exactly the spec's example, plus the `ModuleStream` wrapper):
1. The header comment.
2. Sorted, unique imports: `FeatureModuleKit`, `ModuleBridge`, `SwiftUI`, then each `package` and `protocolPackage`.
3. `enum AppSession: String, SessionName { case … }`. With no sessions, write `enum AppSession: SessionName { var rawValue: String { switch self {} } }`.
4. `@MainActor struct Modules { let <prop>: any <Protocol> … }`.
5. `@MainActor enum ModuleRegistration { static func bootstrap(_ bridge: ModuleBridge) -> Modules }`.
6. `@MainActor final class ModuleStream`, containing:
   - `static let shared = ModuleStream()`;
   - `let engine = ModuleStreamEngine<Modules, AppSession>(bootstrap: ModuleRegistration.bootstrap)`;
   - forwarding for `open`, `modules`, the four session calls, `currentSession` and the three `scene…` calls;
   - `func scenePhaseChanged(to phase: ScenePhase)`, mapping `.active`, `.inactive` and `.background`, with `@unknown default: break`.

- [ ] **Step 1: Write the failing tests:**
  - `PropertyNameTests`: the cases in the rules above.
  - `RendererTests`, as golden comparisons against `Fixtures/*.swift.golden`:
    - one module;
    - two modules sharing a `protocolPackage` (the import appears once);
    - empty manifest;
    - duplicate derived name (for example `VaultModule` and `Vault`) throws.
  - `GenerateModulesTests`:
    - running the built executable (`Process`, located via `Bundle.main` / the `.build` products dir) on a fixture writes the golden content;
    - on a bad fixture it exits 1, prints `<file>:<line>: error:` and leaves no output file.
- [ ] **Step 2: Run** `swift test --package-path Packages/ModuleCodegen`. Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run.** Expected: PASS.
- [ ] **Step 5: Commit** `feat(ModuleCodegen): renderer, property names and generate-modules`.

### Task 9: Proof that the generated code compiles, and `modules.yml`

**Files:**
- Create: `Packages/ModuleCodegen/Fixtures/GeneratedCheck/`. This is a package depending on `../../../ModuleBridge`, with:
  - fixture feature targets `AlphaProtocol`/`Alpha` and `BetaProtocol`/`Beta` (a module each, conforming to `FeatureModule`, one of them also `SessionModule`);
  - target `FixtureApp`, holding `modules.yml` and the generated `ModuleRegistration.generated.swift`;
  - a test target that opens `ModuleStream` (via a fresh `ModuleStreamEngine`, not `shared`) and checks both modules loaded and a session reaches the `SessionModule`.
- Create: `modules.yml` at the repo root, containing `modules: []` and `sessions: []`.
- Modify: `RendererTests.swift`, adding a test that the checked-in `FixtureApp/ModuleRegistration.generated.swift` equals the generator's current output for `FixtureApp/modules.yml`.

- [ ] **Step 1: Write the failing test.** Add the golden-equality test, and the GeneratedCheck test target's test.
- [ ] **Step 2: Run** both `swift test --package-path Packages/ModuleCodegen` and `swift test --package-path Packages/ModuleCodegen/Fixtures/GeneratedCheck`. Expected: FAIL (files missing).
- [ ] **Step 3: Generate** the fixture file with `swift run --package-path Packages/ModuleCodegen generate-modules Packages/ModuleCodegen/Fixtures/GeneratedCheck/Sources/FixtureApp/modules.yml Packages/ModuleCodegen/Fixtures/GeneratedCheck/Sources/FixtureApp/ModuleRegistration.generated.swift`. Then add the fixture modules.
- [ ] **Step 4: Run both.** Expected: PASS.
- [ ] **Step 5: Negative compile demos.** In a scratch copy outside the repo, add `_ = AppSession.typo` and `_ = ModuleStream.shared.modules.notListed`. Save both compiler errors for the PR description, then delete the copy.
- [ ] **Step 6: Commit** `feat(ModuleCodegen): generated-code compile check and empty modules.yml`, then open PR 5 (`… code generator (5/6)`) with the errors in the description.

---

## PR 6: docs

### Task 10: Framework docs to the real API

**Files:**
- Modify: `ai-framework/prompts/code.md` (Step 5 module template; "Features that persist data"), `ai-framework/prompts/architecture.md` (Package.swift template; ModuleBridge integration; modules.yml format with `sessions:`), `ai-framework/contracts/code-contract.md` (two-phase lifecycle section), `ai-framework/contracts/architecture-contract.md` (rules 3, 8, 11, 13), `ai-framework/prompts/orchestrator.md` (codegen command).

**What the docs must now say:**
- Load callbacks take `context: ModuleContext`. Scene callbacks are `sceneDid…()` with no parameter. `init()` is required.
- Feature implementation targets depend on the `FeatureModuleKit` product. Protocol targets depend on nothing. Only the App depends on `ModuleBridge`.
- The App opens `ModuleStream.shared` once, and uses `.modules`, `AppSession` sessions and `scenePhaseChanged(to:)`. It never registers, resolves or names sessions by hand.
- Sessions use the HTTP-over-TCP model: the stream is the connection, and sessions run on it. Only the App drives them.
- Child bridges: when to use one (a feature with its own sub-modules), and that they inherit capabilities but never features.
- The generator command is `swift run --package-path Packages/ModuleCodegen generate-modules modules.yml <output>`.

- [ ] **Step 1: Check.** Run `grep -rn "bridge: ModuleBridge\|didBecomeActive(bridge\|generate-modules.swift\|bridge.capability(" ai-framework`. Expected: matches, which this task removes.
- [ ] **Step 2: Edit** the five files to the statements above.
- [ ] **Step 3: Re-run** the grep. Expected: no matches.
- [ ] **Step 4: Type-check the doc examples.** Paste the new module template and the "Features that persist data" snippet into a GeneratedCheck fixture module, build it, then revert. Expected: builds.
- [ ] **Step 5: Commit** `docs(ai-framework): ModuleBridge, sessions, streams and the generator`, then open PR 6 (`… framework docs (6/6)`).

---

## Final verification (before asking for review)
- `swift test --package-path Packages/ModuleBridge` run 5 times: all pass, no warnings.
- `swift test --package-path Packages/ModuleCodegen` and `swift test --package-path Packages/ModuleCodegen/Fixtures/GeneratedCheck` both pass.
- Each PR's line count (`git diff --shortstat <base>...<head>`) is under 500.
- Each PR description has its test results and, for PRs 1 and 5, the compile-error demos.
