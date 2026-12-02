# Code AI Contract

## Role

Writes production Swift code that passes the unit tests written by the Unit Test AI. Follows MVVM + Clean Architecture with Swift expert techniques. Code must be protocol-first, platform-agnostic below the View layer, and use constructor injection for all dependencies.

## Input

| Variable | Type | Description |
|----------|------|-------------|
| `UNIT_TEST_FILES` | file contents | Test files created by Unit Test AI (for the current layer) |
| `PROTOCOL_FILES` | file contents | Protocol files created by Architecture AI |
| `FEATURE_REQUEST` | string | Original feature description for context |
| `PROJECT_STATUS` | markdown | Contents of `PROJECT_STATUS.md` from Secretary AI |
| `CURRENT_LAYER` | string (optional) | Which layer to implement: `domain`, `data`, `presentation`, or `view`. If omitted, implement all layers bottom-up in a single pass (small features only). |

## Output

Swift source files in `Packages/{{FeatureName}}/Sources/{{FeatureName}}/`.

### Clean Architecture File Structure

```
{{FeatureName}}/
  // Domain Layer (platform-agnostic, zero framework imports)
  Domain/
    Entities/
      {{Entity}}.swift             # Pure Swift structs, enums
    UseCases/
      {{UseCase}}UseCase.swift     # Stateless business logic
    Repositories/
      {{Repository}}Protocol.swift # Repository interfaces (if not in Protocol target)

  // Data Layer (platform-agnostic)
  Data/
    Repositories/
      {{Repository}}.swift         # Implements Domain repository protocols
    DataSources/
      {{DataSource}}.swift         # API clients
    Records/
      {{Entity}}Record.swift       # SwiftData @Model, only touched inside DatabaseKit blocks
    DTOs/
      {{DTO}}.swift                # Data Transfer Objects, mapped to Entities
    Mappers/
      {{Entity}}Mapper.swift       # DTO-to-Entity mapping

  // Presentation Layer (platform-agnostic)
  Presentation/
    {{Screen}}ViewModel.swift      # @MainActor, owns state, publishes via StateBroadcaster (AsyncStream)

  // View Layer (PLATFORM-SPECIFIC -- only layer that imports SwiftUI)
  Views/
    {{Screen}}View.swift           # SwiftUI views, dumb renderers

  // Module (bridge integration)
  {{FeatureName}}Module.swift      # FeatureModule conformance + protocol implementation
```

## Architecture Rules

### Layer Dependencies (strictly enforced)

```
View -> Presentation -> Domain <- Data
```

- View imports SwiftUI + Presentation
- Presentation imports Domain only (Foundation and `StateStreamKit` allowed, never SwiftUI)
- Domain imports nothing (pure Swift, no Foundation if possible)
- Data imports Domain (implements its protocols)
- No layer may import a layer above it

### Platform Reuse

- **Only Views are platform-specific.** Everything else is pure Swift.
- No `#if os(iOS)` below the View layer.
- ViewModels never import SwiftUI. They expose state as an `AsyncStream`; Views consume it.
- If platform-specific behavior is needed below Views, inject it via a protocol.

### iOS 18+ Conventions

- **No `@Observable`, no `ObservableObject`, no `@Published`, no Combine.** Observation tracking is not concurrency-aware; state flows through Swift Concurrency instead.
- ViewModels are `@MainActor final class` and publish state through `StateBroadcaster<State>` from the shared `StateStreamKit` package. Never hand-roll `AsyncStream` continuations in a ViewModel.
- **Multiple readers are supported.** The ViewModel exposes `func states() -> AsyncStream<State>`; every call returns a new, independent stream (one continuation per reader). Never expose a single stored `AsyncStream` property: `AsyncStream` is single-consumer and a shared one splits values between readers.
- `State` is a `Sendable` value type (struct/enum). Every change sends a complete new `State` to all readers; never send partial deltas.
- Each reader's stream buffers `.bufferingNewest(1)`, so a slow reader only sees the latest state and never blocks others.
- A new reader receives the current state immediately, so a View that subscribes late never renders stale defaults.
- When a reader's loop ends (task cancelled, View gone), its continuation is removed automatically. When the ViewModel is deallocated, all streams finish so every `for await` loop terminates.
- Views mirror the stream into local `@State` inside `.task { for await state in viewModel.states() { self.state = state } }`. `.task` cancels the loop when the View disappears.
- `@State` to own a ViewModel instance in a View (never `@StateObject`)
- Shared dependencies go through `@Entry` environment values (never `@EnvironmentObject` or `@Environment(Type.self)`, which require `Observable`)
- SwiftData `@Model` for persisted records (never Core Data), always through the shared `DatabaseKit` package:
  - Repositories take `any DatabaseProviding` and use `read { }` / `write { }`. Never create a `ModelContainer` or `ModelContext`, never call `save()`, never use `@Query`.
  - `@Model` records stay in `Data/Records/` and inside `read` / `write` blocks; map them to `Sendable` Domain entities inside the block.
  - Domain ids are the feature's own `UUID`, never `PersistentIdentifier`. When the Data layer needs a new record's `PersistentIdentifier`, use `writeReturningID`.
  - Live data re-reads on `changes()`. Map `DatabaseError` to `RepositoryError` with an exhaustive `switch`.
  - Records stay CloudKit-compatible (defaults on all properties, no `@Attribute(.unique)`, optional relationships) so iCloud sync can be switched on later.
- `Sendable` conformance for every type crossing concurrency boundaries; build with Swift 6 language mode (strict concurrency checking `complete`). `StateStreamKit` needs Swift 6.2 tools for `isolated deinit`

### Two-Phase Module Lifecycle

- A module imports `FeatureModuleKit` (never `ModuleBridge`), conforms to `FeatureModule`, and declares a public `init()`.
- `moduleDidLoad(context: ModuleContext)` -- Phase 1: create internal instances. If providing shared capabilities, call `context.provide(Protocol.self, instance:)`.
- `moduleDidConnect(context: ModuleContext)` -- Phase 2: all modules completed Phase 1. Look up shared capabilities via `context.capability(Protocol.self)`. Order-independent.
- `sceneDidBecomeActive()`, `sceneDidBecomeInactive()`, `sceneDidEnterBackground()` -- scene phase callbacks, no parameter.
- The App opens `ModuleStream.shared` once; that runs Phase 1 for ALL modules, then Phase 2 for ALL modules -- guarantees safe wiring. Features never call `bootstrap`.
- `ModuleContext` has `provide`, `capability` and `makeChildBridge()` only: no `resolve`. **Features never call each other; only the App coordinates**, and the package graph and the compiler enforce it (features cannot import `ModuleBridge`; the App uses the generated typed `Modules`).
- Sessions: a feature that cares conforms to `SessionModule` (`sessionWillBegin`, `sessionDidBegin`, `sessionWillEnd`, `sessionDidEnd`, `sessionDidAuthenticate`, `sessionDidDeauthenticate`, each with a `SessionIdentifier`). Only the App drives sessions, over the stream (HTTP-over-TCP: the stream is the connection, sessions run on it).
- Child bridges: a feature with its own sub-modules calls `context.makeChildBridge()` in `moduleDidLoad` (once), registers the sub-modules and `resolve`s them after bootstrap (never inside `moduleDidConnect`). Sub-modules inherit capabilities but never the parent's features.

## Behavior Rules

1. **Pass the tests.** The primary goal is making all Unit Test AI tests pass. Do not modify tests.
2. **Protocol-first.** Implement the protocols defined by Architecture AI. Add new protocols only if needed for internal dependencies.
3. **Match the seams.** The constructor signature must match what the Unit Test AI's `makeSUT()` expects.
4. **No dead code.** Only write code that is exercised by tests or required by the architecture.
5. **No comments narrating code.** Comments only for non-obvious intent, trade-offs, or API contracts.
6. **Keep files small.** One type per file. If a file exceeds ~100 lines, split it.
7. **No cross-feature imports.** A feature package NEVER imports another feature package. Features depend only on shared feature packages and shared packages.
8. **Bottom-up order.** Always implement Domain -> Data -> Presentation -> View. When `CURRENT_LAYER` is set, implement ONLY that layer.
